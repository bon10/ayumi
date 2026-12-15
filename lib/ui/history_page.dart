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
          itemCount: items.length,
          itemBuilder: (context, i) {
            final item = items[i];
            if (item is (String, PeriodTotals)) {
              final (title, t) = item;
              return ListTile(
                tileColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                title: Text(title, style: Theme.of(context).textTheme.titleSmall),
                trailing: Text(
                  '${formatKm(t.totalDistance)} km（ラン ${formatKm(t.runDistance)} / ウォーク ${formatKm(t.walkDistance)}）',
                ),
              );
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
    return Dismissible(
      key: ValueKey(r.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Theme.of(context).colorScheme.errorContainer,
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
        title: Text('${DateFormat('M/d（E） H:mm', 'ja').format(r.startedAt)}  ${r.menuName}'),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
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
        trailing: r.healthSynced ? const Icon(Icons.favorite, size: 16) : null,
        onTap: () => Navigator.of(context).push(WorkoutDetailPage.route(r)),
      ),
    );
  }
}
