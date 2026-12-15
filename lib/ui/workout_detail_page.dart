import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../app/providers.dart';
import '../domain/pace.dart';
import '../domain/workout_detail.dart';
import '../domain/workout_record.dart';
import '../domain/workout_tracker.dart';
import 'widgets/stat_tile.dart';

final _routeProvider = FutureProvider.autoDispose.family<List<RoutePoint>, int>(
  (ref, id) => ref.read(workoutRepositoryProvider).routeOf(id),
);

final _heartRateProvider = FutureProvider.autoDispose.family<List<HeartRateSample>?, ({DateTime start, DateTime end})>(
  (ref, range) => ref.read(healthServiceProvider).readHeartRate(range.start, range.end),
);

/// 保存した 1 回分の記録の詳細。合計、ラン／ウォーク別の内訳、ペース・高度・心拍の推移を出す。
class WorkoutDetailPage extends ConsumerWidget {
  const WorkoutDetailPage({super.key, required this.record});

  final WorkoutRecord record;

  static Route<void> route(WorkoutRecord record) =>
      MaterialPageRoute(builder: (_) => WorkoutDetailPage(record: record));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = record;
    final route = ref.watch(_routeProvider(r.id!));
    final hrRange = (start: r.startedAt, end: r.endedAt);
    final heartRate = ref.watch(_heartRateProvider(hrRange));
    final threshold = ref.watch(settingsProvider).value?.runThresholdSecPerKm;
    final timeline = route.value == null
        ? null
        : buildTimeline(
            route.value!,
            start: r.startedAt,
            classifier: threshold == null ? null : RunWalkClassifier(runThresholdSecPerKm: threshold),
          );
    final elevation = timeline == null ? null : elevationChange(timeline);
    final hrSamples = heartRate.value;
    final hr = hrSamples == null ? null : HeartRateSummary.of(hrSamples);
    final maxMinutes = _minutes(r.endedAt.difference(r.startedAt));
    final theme = Theme.of(context);

    // 心拍は本アプリに保存せず、詳細を開くたびにヘルスケアから読む。スマートウォッチの心拍がヘルスケアに届くのは
    // 記録を終えたあとになることがあるため、届いたあとに画面を開き直さなくても読み直せるようにする。
    Future<void> reloadHeartRate() async {
      ref.invalidate(_heartRateProvider(hrRange));
      await ref.read(_heartRateProvider(hrRange).future);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(DateFormat('M/d（E） H:mm', 'ja').format(r.startedAt)),
        actions: [
          IconButton(
            tooltip: '心拍を読み直す',
            icon: const Icon(Icons.refresh),
            onPressed: heartRate.isLoading ? null : reloadHeartRate,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: reloadHeartRate,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _Panel(
                title: r.menuName,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: StatTile(label: '距離', value: '${formatKm(r.totalDistance)} km', large: true),
                        ),
                        Expanded(
                          child: StatTile(label: '時間', value: formatDuration(r.activeDuration), large: true),
                        ),
                        Expanded(
                          child: StatTile(label: '平均ペース', value: '${formatPace(r.averagePace)}/km', large: true),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: StatTile(
                            label: '上り / 下り',
                            value: elevation == null
                                ? '--'
                                : '↑${elevation.gain.round()} m / ↓${elevation.loss.round()} m',
                          ),
                        ),
                        Expanded(
                          child: StatTile(
                            label: '心拍 平均 / 最大',
                            value: hr == null ? '--' : '${hr.average.round()} / ${hr.max.round()} bpm',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _Panel(
                title: 'ラン／ウォーク別',
                child: _BreakdownTable(record: r),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('推移', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                    Text(
                      '横軸は記録を始めてからの時間（分）',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (route.isLoading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (timeline == null || timeline.length < 2)
                const _Panel(child: Text('この記録には推移を出せるだけの経路が残っていません'))
              else ...[
                _Panel(
                  title: 'ペース（/km）',
                  legend: [('ラン', runColor(context)), ('ウォーク', walkColor(context))],
                  child: _PaceChart(samples: timeline, maxMinutes: maxMinutes),
                ),
                _Panel(
                  title: '高度（m）',
                  child: elevation == null
                      ? const Text('この記録には使える高度がありません。高度は今回の更新より後の記録から残ります')
                      : _AltitudeChart(samples: timeline, maxMinutes: maxMinutes),
                ),
              ],
              _Panel(
                title: '心拍（bpm）',
                child: switch (heartRate) {
                  AsyncLoading() => const Center(child: CircularProgressIndicator()),
                  _ when hrSamples == null => const Text('ヘルスケアから心拍を読めませんでした。ヘルスケアで Ayumi に心拍の読み取りを許可してください'),
                  _ when hrSamples.isEmpty => const Text(
                    'この時間帯の心拍はヘルスケアにありません。スマートウォッチの心拍がヘルスケアに届いたあと、右上の更新ボタンを押すか、'
                    '画面を下に引くと読み直します。ヘルスケアで心拍の読み取りを許可していないときも表示されません',
                  ),
                  _ => _HeartRateChart(samples: hrSamples, start: r.startedAt, maxMinutes: maxMinutes),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

double _minutes(Duration d) => d.inMilliseconds / 60000;

/// ラン／ウォークそれぞれの距離・時間・平均ペース。
class _BreakdownTable extends StatelessWidget {
  const _BreakdownTable({required this.record});

  final WorkoutRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = record;
    TableRow row(String label, Color? color, String distance, String time, String pace, {bool header = false}) {
      final style = header ? theme.textTheme.labelMedium : theme.textTheme.bodyLarge;
      Widget cell(String text, {TextAlign align = TextAlign.end}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(text, style: style, textAlign: align),
      );
      return TableRow(
        children: [
          Row(
            children: [
              if (color != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
              ],
              cell(label, align: TextAlign.start),
            ],
          ),
          cell(distance),
          cell(time),
          cell(pace),
        ],
      );
    }

    return Table(
      columnWidths: const {
        0: FlexColumnWidth(1.1),
        1: FlexColumnWidth(),
        2: FlexColumnWidth(),
        3: FlexColumnWidth(1.2),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(horizontalInside: BorderSide(color: theme.dividerColor)),
      children: [
        row('', null, '距離', '時間', '平均ペース', header: true),
        row(
          'ラン',
          runColor(context),
          '${formatKm(r.runDistance)} km',
          formatDuration(r.runDuration),
          '${formatPace(r.runPace)}/km',
        ),
        row(
          'ウォーク',
          walkColor(context),
          '${formatKm(r.walkDistance)} km',
          formatDuration(r.walkDuration),
          '${formatPace(r.walkPace)}/km',
        ),
      ],
    );
  }
}

/// 詳細の 1 つのまとまり。まとまりごとに背景の濃さを変えて、どこからどこまでが同じ話かを分かるようにする。
class _Panel extends StatelessWidget {
  const _Panel({this.title, required this.child, this.legend = const []});

  final String? title;
  final Widget child;
  final List<(String, Color)> legend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null || legend.isNotEmpty) ...[
              Row(
                children: [
                  if (title != null)
                    Expanded(
                      child: Text(title!, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    )
                  else
                    const Spacer(),
                  for (final (label, color) in legend) ...[
                    Container(
                      width: 14,
                      height: 4,
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(width: 4),
                    Text(label, style: theme.textTheme.labelMedium),
                    const SizedBox(width: 10),
                  ],
                ],
              ),
              const SizedBox(height: 12),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// 経過（分）を横軸にした折れ線の共通の見た目。
LineChartData _timelineChart(
  BuildContext context, {
  required List<(List<FlSpot>, Color)> series,
  required double maxMinutes,
  required Widget Function(double value) leftLabel,
  double? minY,
  double? maxY,
  List<VerticalRangeAnnotation> bands = const [],
}) {
  final theme = Theme.of(context);
  final step = maxMinutes <= 15
      ? 5.0
      : maxMinutes <= 60
      ? 10.0
      : 20.0;
  return LineChartData(
    minX: 0,
    maxX: maxMinutes <= 0 ? 1 : maxMinutes,
    minY: minY,
    maxY: maxY,
    gridData: FlGridData(
      drawVerticalLine: false,
      getDrawingHorizontalLine: (_) => FlLine(color: theme.colorScheme.outlineVariant, strokeWidth: 0.8),
    ),
    borderData: FlBorderData(show: false),
    lineTouchData: const LineTouchData(enabled: false),
    rangeAnnotations: RangeAnnotations(verticalRangeAnnotations: bands),
    titlesData: FlTitlesData(
      topTitles: const AxisTitles(),
      rightTitles: const AxisTitles(),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 44,
          getTitlesWidget: (value, meta) {
            if (value == meta.min || value == meta.max) return const SizedBox.shrink();
            return SideTitleWidget(meta: meta, child: leftLabel(value));
          },
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 22,
          interval: step,
          getTitlesWidget: (value, meta) => SideTitleWidget(
            meta: meta,
            child: Text('${value.round()}', style: theme.textTheme.labelSmall),
          ),
        ),
      ),
    ),
    lineBarsData: [
      for (final (spots, color) in series)
        LineChartBarData(spots: spots, color: color, barWidth: 2.5, dotData: const FlDotData(show: false)),
    ],
  );
}

/// 点を並べ、区切りが変わるところで線を切る。
List<FlSpot> _spots<T>(List<T> items, double? Function(T) y, double Function(T) x, int Function(T) segment) {
  final spots = <FlSpot>[];
  int? lastSegment;
  for (final item in items) {
    final v = y(item);
    final seg = segment(item);
    if (v == null) {
      if (spots.isNotEmpty && spots.last != FlSpot.nullSpot) spots.add(FlSpot.nullSpot);
      continue;
    }
    if (lastSegment != null && seg != lastSegment && spots.isNotEmpty && spots.last != FlSpot.nullSpot) {
      spots.add(FlSpot.nullSpot);
    }
    lastSegment = seg;
    spots.add(FlSpot(x(item), v));
  }
  return spots;
}

/// ペースの推移。速いほど上に来るよう、ペースの符号を反転して描く。
/// 線そのものをラン／ウォークの色で塗り分け、区間の背景にも薄く同じ色を敷く。
/// 背景の色だけでは、ラン／ウォークの境目が線のどこにあるかを読み取りにくかったため。
class _PaceChart extends StatelessWidget {
  const _PaceChart({required this.samples, required this.maxMinutes});

  final List<TimelineSample> samples;
  final double maxMinutes;

  /// これより遅いペースは図の下端にそろえる。止まりかけの数十分/km まで描くと、走っている間の変化が潰れるため。
  static const _slowestShown = 20 * 60.0;
  static const _fastestShown = 3 * 60.0;

  double? _y(TimelineSample s) {
    final speed = s.speedMps;
    if (speed == null || s.state == MoveState.stopped) return null;
    final pace = paceFromSpeed(speed);
    if (pace == null) return null;
    return -pace.clamp(_fastestShown, _slowestShown);
  }

  /// [state] の間だけを結んだ線。動きが変わった点は、変わる前の動きの線にも含めて、色の境目で線が途切れないようにする。
  List<FlSpot> _seriesOf(MoveState? state) {
    final spots = <FlSpot>[];
    void cut() {
      if (spots.isNotEmpty && spots.last != FlSpot.nullSpot) spots.add(FlSpot.nullSpot);
    }

    for (var i = 0; i < samples.length; i++) {
      final s = samples[i];
      final y = _y(s);
      final prev = i > 0 ? samples[i - 1] : null;
      final continuesFromState = prev != null && prev.state == state && prev.segment == s.segment && _y(prev) != null;
      if (y == null || (s.state != state && !continuesFromState)) {
        cut();
        continue;
      }
      if (prev != null && prev.segment != s.segment) cut();
      spots.add(FlSpot(_minutes(s.offset), y));
    }
    return spots;
  }

  @override
  Widget build(BuildContext context) {
    final run = runColor(context);
    final walk = walkColor(context);
    final series = [
      (_seriesOf(MoveState.run), run),
      (_seriesOf(MoveState.walk), walk),
      // 動きを決められなかった点（設定を読み込む前の古い記録など）は、どちらでもない色で描く。
      (_seriesOf(null), Theme.of(context).colorScheme.onSurfaceVariant),
    ];
    final ys = [for (final s in samples) _y(s)].whereType<double>();
    final minY = ys.isEmpty ? -_slowestShown : (ys.reduce((a, b) => a < b ? a : b) - 30);
    final maxY = ys.isEmpty ? -_fastestShown : (ys.reduce((a, b) => a > b ? a : b) + 30);
    final bands = [
      for (final span in stateSpans(samples))
        VerticalRangeAnnotation(
          x1: _minutes(span.from),
          x2: _minutes(span.to),
          color: (span.state == MoveState.run ? run : walk).withValues(alpha: 0.12),
        ),
    ];
    return SizedBox(
      height: 180,
      child: LineChart(
        _timelineChart(
          context,
          series: series,
          maxMinutes: maxMinutes,
          minY: minY,
          maxY: maxY,
          bands: bands,
          leftLabel: (v) => Text(formatPace(-v), style: Theme.of(context).textTheme.labelSmall),
        ),
      ),
    );
  }
}

class _AltitudeChart extends StatelessWidget {
  const _AltitudeChart({required this.samples, required this.maxMinutes});

  final List<TimelineSample> samples;
  final double maxMinutes;

  @override
  Widget build(BuildContext context) {
    final spots = _spots<TimelineSample>(samples, (s) => s.altitude, (s) => _minutes(s.offset), (s) => s.segment);
    final ys = spots.where((s) => s != FlSpot.nullSpot).map((s) => s.y);
    // 高低差が小さい記録でも、数 m の揺れが山のように見えないよう、縦軸は少なくとも 20 m の幅をとる。
    final lo = ys.reduce((a, b) => a < b ? a : b);
    final hi = ys.reduce((a, b) => a > b ? a : b);
    final pad = ((20 - (hi - lo)) / 2).clamp(2.0, 20.0);
    return SizedBox(
      height: 140,
      child: LineChart(
        _timelineChart(
          context,
          series: [(spots, Colors.brown)],
          maxMinutes: maxMinutes,
          minY: lo - pad,
          maxY: hi + pad,
          leftLabel: (v) => Text('${v.round()}', style: Theme.of(context).textTheme.labelSmall),
        ),
      ),
    );
  }
}

class _HeartRateChart extends StatelessWidget {
  const _HeartRateChart({required this.samples, required this.start, required this.maxMinutes});

  final List<HeartRateSample> samples;
  final DateTime start;
  final double maxMinutes;

  @override
  Widget build(BuildContext context) {
    final spots = [for (final s in samples) FlSpot(_minutes(s.time.difference(start)), s.bpm)];
    final lo = samples.map((s) => s.bpm).reduce((a, b) => a < b ? a : b);
    final hi = samples.map((s) => s.bpm).reduce((a, b) => a > b ? a : b);
    return SizedBox(
      height: 140,
      child: LineChart(
        _timelineChart(
          context,
          series: [(spots, Colors.red)],
          maxMinutes: maxMinutes,
          minY: lo - 10,
          maxY: hi + 10,
          leftLabel: (v) => Text('${v.round()}', style: Theme.of(context).textTheme.labelSmall),
        ),
      ),
    );
  }
}
