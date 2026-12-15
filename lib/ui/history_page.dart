import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../app/providers.dart';
import '../domain/pace.dart';
import '../domain/workout_record.dart';
import 'widgets/stat_tile.dart';
import 'workout_detail_page.dart';

class HistoryPage extends ConsumerWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workouts = ref.watch(workoutsProvider);
    return workouts.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('記録を読み込めませんでした\n$e')),
      data: (records) {
        if (records.isEmpty) {
          return const Center(child: Text('まだ記録がありません'));
        }
        // 月ごとに見出しを入れる。
        final items = <Object>[];
        String? month;
        for (final r in records) {
          final m = DateFormat('yyyy年M月').format(r.startedAt);
          if (m != month) {
            month = m;
            final range = DateRange.monthOf(r.startedAt);
            items.add((m, totalsIn(records, range)));
          }
          items.add(r);
        }
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 16),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final item = items[i];
            if (item is (String, PeriodTotals)) {
              final (title, t) = item;
              return _MonthHeader(title: title, totals: t);
            }
            return _WorkoutTile(record: item as WorkoutRecord);
          },
        );
      },
    );
  }
}

class _WorkoutTile extends ConsumerWidget {
  const _WorkoutTile({required this.record});

  final WorkoutRecord record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = record;
    final theme = Theme.of(context);
    // 1 件ずつをカードに収め、件と件の境目と、押せる範囲が分かるようにする。
    return Card.filled(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      clipBehavior: Clip.antiAlias,
      child: Dismissible(
        key: ValueKey(r.id),
        direction: DismissDirection.endToStart,
        background: Container(
          color: theme.colorScheme.errorContainer,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          child: const Icon(Icons.delete_outline),
        ),
        confirmDismiss: (_) => showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('この記録を削除しますか？'),
            content: const Text('アプリ内の記録だけを削除します。ヘルスケアに書き込んだ記録はヘルスケア側で削除してください。'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('削除')),
            ],
          ),
        ),
        onDismissed: (_) => ref.read(workoutsProvider.notifier).delete(r.id!),
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
          title: Row(
            children: [
              Text(
                DateFormat('M/d（E） H:mm', 'ja').format(r.startedAt),
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  r.menuName,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
              if (r.healthSynced)
                Row(
                  children: [
                    Icon(Icons.check, size: 14, color: theme.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 2),
                    Text(
                      'ヘルスケア',
                      style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(child: StatTile(label: '距離', value: '${formatKm(r.totalDistance)} km')),
                Expanded(child: StatTile(label: 'ラン', value: '${formatKm(r.runDistance)} km', color: runColor(context))),
                Expanded(
                  child: StatTile(label: 'ウォーク', value: '${formatKm(r.walkDistance)} km', color: walkColor(context)),
                ),
                Expanded(child: StatTile(label: '平均ペース', value: '${formatPace(r.averagePace)}/km')),
              ],
            ),
          ),
          onTap: () => Navigator.of(context).push(WorkoutDetailPage.route(r)),
        ),
      ),
    );
  }
}

/// 月の見出しと、その月の合計。
class _MonthHeader extends StatelessWidget {
  const _MonthHeader({required this.title, required this.totals});

  final String title;
  final PeriodTotals totals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = totals;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const Spacer(),
          Text(
            '${formatKm(t.totalDistance)} km（ラン ${formatKm(t.runDistance)} / ウォーク ${formatKm(t.walkDistance)}）',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
