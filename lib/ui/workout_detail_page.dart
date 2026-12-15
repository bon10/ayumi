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
    final heartRate = ref.watch(_heartRateProvider((start: r.startedAt, end: r.endedAt)));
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
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(DateFormat('M/d（E） H:mm', 'ja').format(r.startedAt))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(r.menuName, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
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
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: '上り / 下り',
                    value: elevation == null ? '--' : '↑${elevation.gain.round()} m / ↓${elevation.loss.round()} m',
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
            const SizedBox(height: 16),
            _BreakdownTable(record: r),
            const SizedBox(height: 24),
            Text('推移', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('横軸は記録を始めてからの時間（分）', style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            if (route.isLoading)
              const Center(child: CircularProgressIndicator())
            else if (timeline == null || timeline.length < 2)
              const Text('この記録には推移を出せるだけの経路が残っていません')
            else ...[
              _ChartSection(
                title: 'ペース（/km）',
                legend: [('ラン', runColor(context)), ('ウォーク', walkColor(context))],
                child: _PaceChart(samples: timeline, maxMinutes: _minutes(r.endedAt.difference(r.startedAt))),
              ),
              const SizedBox(height: 16),
              _ChartSection(
                title: '高度（m）',
                child: elevation == null
                    ? const Text('この記録には使える高度がありません。高度は今回の更新より後の記録から残ります')
                    : _AltitudeChart(samples: timeline, maxMinutes: _minutes(r.endedAt.difference(r.startedAt))),
              ),
            ],
            const SizedBox(height: 16),
            _ChartSection(
              title: '心拍（bpm）',
              child: switch (heartRate) {
                AsyncLoading() => const Center(child: CircularProgressIndicator()),
                _ when hrSamples == null => const Text('ヘルスケアから心拍を読めませんでした。ヘルスケアで Ayumi に心拍の読み取りを許可してください'),
                _ when hrSamples.isEmpty => const Text(
                  'この時間帯の心拍はヘルスケアにありません。スマートウォッチを着けて記録すると表示されます。ヘルスケアで心拍の読み取りを許可していないときも表示されません',
                ),
                _ => _HeartRateChart(
                  samples: hrSamples,
                  start: r.startedAt,
                  maxMinutes: _minutes(r.endedAt.difference(r.startedAt)),
                ),
              },
            ),
          ],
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

class _ChartSection extends StatelessWidget {
  const _ChartSection({required this.title, required this.child, this.legend = const []});

  final String title;
  final Widget child;
  final List<(String, Color)> legend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(title, style: theme.textTheme.labelLarge),
            const Spacer(),
            for (final (label, color) in legend) ...[
              Container(width: 10, height: 10, color: color.withValues(alpha: 0.25)),
              const SizedBox(width: 4),
              Text(label, style: theme.textTheme.labelSmall),
              const SizedBox(width: 8),
            ],
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

/// 経過（分）を横軸にした折れ線の共通の見た目。
LineChartData _timelineChart(
  BuildContext context, {
  required List<FlSpot> spots,
  required double maxMinutes,
  required Color color,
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
      getDrawingHorizontalLine: (_) => FlLine(color: theme.dividerColor, strokeWidth: 0.5),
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
    lineBarsData: [LineChartBarData(spots: spots, color: color, barWidth: 2, dotData: const FlDotData(show: false))],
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

/// ペースの推移。速いほど上に来るよう、ペースの符号を反転して描く。ランとウォークの区間を背景の色で示す。
class _PaceChart extends StatelessWidget {
  const _PaceChart({required this.samples, required this.maxMinutes});

  final List<TimelineSample> samples;
  final double maxMinutes;

  /// これより遅いペースは図の下端にそろえる。止まりかけの数十分/km まで描くと、走っている間の変化が潰れるため。
  static const _slowestShown = 20 * 60.0;
  static const _fastestShown = 3 * 60.0;

  @override
  Widget build(BuildContext context) {
    final run = runColor(context);
    final walk = walkColor(context);
    final spots = _spots<TimelineSample>(
      samples,
      (s) {
        final speed = s.speedMps;
        if (speed == null || s.state == MoveState.stopped) return null;
        final pace = paceFromSpeed(speed);
        if (pace == null) return null;
        return -pace.clamp(_fastestShown, _slowestShown);
      },
      (s) => _minutes(s.offset),
      (s) => s.segment,
    );
    final ys = spots.where((s) => s != FlSpot.nullSpot).map((s) => s.y);
    final minY = ys.isEmpty ? -_slowestShown : (ys.reduce((a, b) => a < b ? a : b) - 30);
    final maxY = ys.isEmpty ? -_fastestShown : (ys.reduce((a, b) => a > b ? a : b) + 30);
    final bands = [
      for (final span in stateSpans(samples))
        VerticalRangeAnnotation(
          x1: _minutes(span.from),
          x2: _minutes(span.to),
          color: (span.state == MoveState.run ? run : walk).withValues(alpha: 0.18),
        ),
    ];
    return SizedBox(
      height: 180,
      child: LineChart(
        _timelineChart(
          context,
          spots: spots,
          maxMinutes: maxMinutes,
          color: Theme.of(context).colorScheme.onSurface,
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
          spots: spots,
          maxMinutes: maxMinutes,
          color: Colors.brown,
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
          spots: spots,
          maxMinutes: maxMinutes,
          color: Colors.red,
          minY: lo - 10,
          maxY: hi + 10,
          leftLabel: (v) => Text('${v.round()}', style: Theme.of(context).textTheme.labelSmall),
        ),
      ),
    );
  }
}
