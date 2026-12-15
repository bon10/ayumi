import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../app/providers.dart';
import '../app/workout_session.dart';
import '../domain/pace.dart';
import '../domain/workout_record.dart';
import 'menu_select_page.dart';
import 'widgets/stat_tile.dart';
import 'workout_page.dart';

enum _Period { week, month }

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  _Period _period = _Period.week;

  @override
  Widget build(BuildContext context) {
    final workouts = ref.watch(workoutsProvider);
    final session = ref.watch(workoutSessionProvider);
    final theme = Theme.of(context);
    return workouts.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('記録を読み込めませんでした\n$e')),
      data: (records) {
        final now = DateTime.now();
        final range = _period == _Period.week ? DateRange.weekOf(now) : DateRange.monthOf(now);
        final totals = totalsIn(records, range);
        final allTime = PeriodTotals.of(records);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Ayumi', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            SegmentedButton<_Period>(
              segments: const [
                ButtonSegment(value: _Period.week, label: Text('今週')),
                ButtonSegment(value: _Period.month, label: Text('今月')),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() => _period = s.first),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${DateFormat('M/d').format(range.start)}〜${DateFormat('M/d').format(range.end.subtract(const Duration(days: 1)))}',
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(formatKm(totals.totalDistance), style: theme.textTheme.displayMedium),
                        const SizedBox(width: 4),
                        Text('km', style: theme.textTheme.titleLarge),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: StatTile(label: 'ラン', value: '${formatKm(totals.runDistance)} km', color: runColor(context))),
                        Expanded(child: StatTile(label: 'ウォーク', value: '${formatKm(totals.walkDistance)} km', color: walkColor(context))),
                        Expanded(child: StatTile(label: '回数', value: '${totals.count} 回')),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(height: 160, child: _DailyChart(records: records, range: range)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('累計'),
              trailing: Text(
                '${formatKm(allTime.totalDistance)} km（ラン ${formatKm(allTime.runDistance)} / ウォーク ${formatKm(allTime.walkDistance)}）',
              ),
            ),
            const SizedBox(height: 16),
            // 記録は同時に 1 つしか持てない。記録中に新しいメニューを選べると、今の記録がどうなるか分からないため、
            // 記録中は記録画面へ戻る入口に替え、そこで今の記録を終えてから次を始めてもらう。
            if (session.isActive)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                icon: const Icon(Icons.directions_run),
                label: Text(
                  '${session.status == SessionStatus.paused ? '一時停止中' : '記録中'}の${session.menu?.name ?? ''}に戻る',
                ),
                onPressed: () => Navigator.of(context).push(WorkoutPage.route()),
              )
            else
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                icon: const Icon(Icons.play_arrow),
                label: const Text('メニューを選んではじめる'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MenuSelectPage())),
              ),
          ],
        );
      },
    );
  }
}

/// 日ごとのラン・ウォークの距離を積み上げた棒グラフ。
class _DailyChart extends StatelessWidget {
  const _DailyChart({required this.records, required this.range});

  final List<WorkoutRecord> records;
  final DateRange range;

  @override
  Widget build(BuildContext context) {
    final days = range.days();
    final totals = [for (final d in days) totalsIn(records, d)];
    final maxKm = totals.fold<double>(0, (m, t) => t.totalDistance / 1000 > m ? t.totalDistance / 1000 : m);
    final run = runColor(context);
    final walk = walkColor(context);
    final isWeek = days.length <= 7;
    return BarChart(
      BarChartData(
        maxY: maxKm <= 0 ? 1 : maxKm * 1.15,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(enabled: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          topTitles: const AxisTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= days.length) return const SizedBox.shrink();
                final d = days[i].start;
                // 月表示は数字が詰まるので、1 日と 5 の倍数の日だけ出す。
                if (!isWeek && d.day != 1 && d.day % 5 != 0) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    isWeek ? DateFormat('E', 'ja').format(d) : '${d.day}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < days.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: totals[i].totalDistance / 1000,
                  width: isWeek ? 18 : 6,
                  borderRadius: BorderRadius.circular(3),
                  rodStackItems: [
                    BarChartRodStackItem(0, totals[i].runDistance / 1000, run),
                    BarChartRodStackItem(
                      totals[i].runDistance / 1000,
                      totals[i].totalDistance / 1000,
                      walk,
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}
