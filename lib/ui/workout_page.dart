import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/workout_session.dart';
import '../domain/pace.dart';
import '../domain/training_menu.dart';
import '../domain/workout_tracker.dart';
import '../services/health_service.dart';
import 'widgets/stat_tile.dart';

class WorkoutPage extends ConsumerWidget {
  const WorkoutPage({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const WorkoutPage());

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(workoutSessionProvider);
    if (s.status == SessionStatus.finished) return _FinishedView(state: s);
    if (s.status == SessionStatus.idle) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('記録していません')));
    }
    final controller = ref.read(workoutSessionProvider.notifier);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.menu?.name ?? ''),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              children: [
                Icon(s.hasGpsFix ? Icons.gps_fixed : Icons.gps_not_fixed, size: 18, color: s.hasGpsFix ? null : theme.colorScheme.error),
                const SizedBox(width: 4),
                Text(s.hasGpsFix ? 'GPS' : 'GPS 待ち', style: theme.textTheme.labelMedium),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _PaceDisplay(state: s),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: StatTile(label: '距離', value: '${formatKm(s.totalDistance)} km', large: true)),
                Expanded(child: StatTile(label: '時間', value: formatDuration(s.elapsed), large: true)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: StatTile(label: 'ラン', value: '${formatKm(s.runDistance)} km', color: runColor(context))),
                Expanded(child: StatTile(label: 'ウォーク', value: '${formatKm(s.walkDistance)} km', color: walkColor(context))),
              ],
            ),
            const SizedBox(height: 16),
            if (s.menu != null && !s.menu!.isFree) _SegmentCard(state: s, onSkip: controller.skipSegment),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                    icon: Icon(s.status == SessionStatus.paused ? Icons.play_arrow : Icons.pause),
                    label: Text(s.status == SessionStatus.paused ? '再開' : '一時停止'),
                    onPressed: s.status == SessionStatus.paused ? controller.resume : controller.pause,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                    icon: const Icon(Icons.stop),
                    label: const Text('終了'),
                    onPressed: () => _confirmFinish(context, ref),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmFinish(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(workoutSessionProvider.notifier);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('記録を終了しますか？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: const Text('保存せずに終了')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('続ける')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('保存して終了')),
        ],
      ),
    );
    if (!context.mounted) return;
    if (choice == 'save') {
      await controller.finish();
    } else if (choice == 'discard') {
      controller.discard();
      Navigator.of(context).pop();
    }
  }
}

/// 現在のペースを大きく出す。目標の範囲があれば、外れているときに色を変える。
class _PaceDisplay extends StatelessWidget {
  const _PaceDisplay({required this.state});

  final WorkoutSessionState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pace = state.currentPace;
    final range = state.paceRange;
    Color? paceColor;
    String? hint;
    if (pace != null && range != null) {
      if (range.fastest != null && pace < range.fastest!) {
        paceColor = Colors.orange.shade700;
        hint = '速すぎ';
      } else if (range.slowest != null && pace > range.slowest!) {
        paceColor = Colors.blue.shade700;
        hint = '遅すぎ';
      } else {
        paceColor = Colors.green.shade700;
        hint = '目標内';
      }
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('現在のペース', style: theme.textTheme.labelLarge),
                const SizedBox(width: 8),
                Chip(
                  label: Text(state.status == SessionStatus.paused ? '一時停止' : state.moveState.label),
                  avatar: Icon(switch (state.moveState) {
                    MoveState.run => Icons.directions_run,
                    MoveState.walk => Icons.directions_walk,
                    MoveState.stopped => Icons.pause_circle_outline,
                  }, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  formatPace(pace),
                  style: theme.textTheme.displayLarge?.copyWith(
                    color: paceColor,
                    fontWeight: FontWeight.bold,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 4),
                Text('/km', style: theme.textTheme.titleLarge),
              ],
            ),
            if (range != null)
              Text(
                '目標 ${formatPace(range.fastest)}〜${formatPace(range.slowest)}/km${hint == null ? '' : '（$hint）'}',
                style: theme.textTheme.bodyMedium?.copyWith(color: paceColor),
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentCard extends StatelessWidget {
  const _SegmentCard({required this.state, required this.onSkip});

  final WorkoutSessionState state;
  final VoidCallback onSkip;

  String _remainingText(MenuSegment seg, double remaining) => switch (seg.goal) {
    SegmentGoal.time => 'あと ${formatDuration(Duration(seconds: remaining.ceil()))}',
    SegmentGoal.distance => 'あと ${remaining.ceil()} m',
    SegmentGoal.open => '',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seg = state.segment;
    if (state.menuCompleted || seg == null) {
      return Card(
        color: theme.colorScheme.secondaryContainer,
        child: const ListTile(
          leading: Icon(Icons.emoji_events_outlined),
          title: Text('メニュー完了'),
          subtitle: Text('このまま記録を続けるか、終了してください'),
        ),
      );
    }
    final color = seg.kind == SegmentKind.run ? runColor(context) : walkColor(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('区間 ${state.segmentIndex + 1}/${state.segmentCount}', style: theme.textTheme.labelLarge),
                const Spacer(),
                TextButton.icon(onPressed: onSkip, icon: const Icon(Icons.skip_next), label: const Text('次へ')),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(seg.title, style: theme.textTheme.headlineMedium?.copyWith(color: color, fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Text(seg.goalText, style: theme.textTheme.titleMedium),
                const Spacer(),
                if (state.segmentRemaining != null)
                  Text(_remainingText(seg, state.segmentRemaining!), style: theme.textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: state.segmentRatio, color: color, minHeight: 8, borderRadius: BorderRadius.circular(4)),
            if (state.nextSegment != null) ...[
              const SizedBox(height: 8),
              Text('次: ${state.nextSegment!.title} ${state.nextSegment!.goalText}', style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      ),
    );
  }
}

class _FinishedView extends ConsumerWidget {
  const _FinishedView({required this.state});

  final WorkoutSessionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = state.savedRecord;
    final theme = Theme.of(context);
    final healthText = switch (state.healthResult) {
      null => null,
      HealthWriteResult.written => 'ヘルスケアに記録しました',
      HealthWriteResult.notAuthorized => 'ヘルスケアへの書き込みが許可されていません',
      HealthWriteResult.unavailable => 'ヘルスケア（ヘルスコネクト）が使えません',
      HealthWriteResult.failed => 'ヘルスケアへの書き込みに失敗しました',
    };
    void close() {
      final controller = ref.read(workoutSessionProvider.notifier);
      // 先に画面を閉じる。先に状態を戻すと、閉じるアニメーションの間「記録していません」が見えるため。
      Navigator.of(context).pop();
      controller.clear();
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) close();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('おつかれさまでした'), automaticallyImplyLeading: false),
        body: r == null
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(r.menuName, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(formatKm(r.totalDistance), style: theme.textTheme.displayMedium),
                      const SizedBox(width: 4),
                      Text('km', style: theme.textTheme.titleLarge),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: StatTile(label: '時間', value: formatDuration(r.activeDuration))),
                      Expanded(child: StatTile(label: '平均ペース', value: '${formatPace(r.averagePace)}/km')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'ラン',
                          value: '${formatKm(r.runDistance)} km・${formatDuration(r.runDuration)}',
                          color: runColor(context),
                        ),
                      ),
                      Expanded(
                        child: StatTile(
                          label: 'ウォーク',
                          value: '${formatKm(r.walkDistance)} km・${formatDuration(r.walkDuration)}',
                          color: walkColor(context),
                        ),
                      ),
                    ],
                  ),
                  if (healthText != null) ...[
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(r.healthSynced ? Icons.favorite : Icons.heart_broken_outlined),
                      title: Text(healthText),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: close,
                    child: const Text('閉じる'),
                  ),
                ],
              ),
      ),
    );
  }
}
