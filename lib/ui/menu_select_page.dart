import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/workout_session.dart';
import '../domain/pace.dart';
import '../domain/training_menu.dart';
import 'workout_page.dart';

class MenuSelectPage extends ConsumerWidget {
  const MenuSelectPage({super.key});

  Future<void> _start(BuildContext context, WidgetRef ref, TrainingMenu menu) async {
    final session = ref.read(workoutSessionProvider);
    if (session.isActive) {
      Navigator.of(context).pushReplacement(WorkoutPage.route());
      return;
    }
    final error = await ref.read(workoutSessionProvider.notifier).start(menu);
    if (!context.mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    Navigator.of(context).pushReplacement(WorkoutPage.route());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 似たメニューが縦に並ぶと違いを読み取りにくいため、種類ごとに見出しを付けてまとめる。
    final groups = <_MenuKind, List<TrainingMenu>>{};
    for (final menu in presetMenus()) {
      groups.putIfAbsent(_MenuKind.of(menu), () => []).add(menu);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('メニューを選ぶ')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        children: [
          for (final MapEntry(key: kind, value: menus) in groups.entries) ...[
            // フリーは 1 件だけで、見出しとメニュー名が同じ言葉になるため見出しを付けない。
            if (kind == _MenuKind.free) const SizedBox(height: 12) else _GroupHeader(title: kind.label),
            for (final menu in menus) _MenuTile(menu: menu, onTap: () => _start(context, ref, menu)),
          ],
          const _GroupHeader(title: '自分で組む'),
          Card.outlined(
            margin: const EdgeInsets.only(bottom: 8),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
              leading: const Icon(Icons.tune),
              title: Text(
                'インターバルを自分で組む',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '時間または距離で、ランとウォークの長さと回数を決める',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final menu = await showModalBottomSheet<TrainingMenu>(
                  context: context,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) => const _CustomIntervalSheet(),
                );
                if (menu != null && context.mounted) await _start(context, ref, menu);
              },
            ),
          ),
        ],
      ),
    );
  }
}

enum _MenuKind {
  free('フリー', Icons.all_inclusive),
  timeInterval('時間で切り替えるインターバル', Icons.timer_outlined),
  distanceInterval('距離で切り替えるインターバル', Icons.straighten),
  lsd('LSD', Icons.timelapse);

  const _MenuKind(this.label, this.icon);

  final String label;
  final IconData icon;

  static _MenuKind of(TrainingMenu menu) => menu.isFree
      ? free
      : menu.segments.any((s) => s.label == 'LSD')
      ? lsd
      : menu.segments.any((s) => s.goal == SegmentGoal.distance)
      ? distanceInterval
      : timeInterval;
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.menu, required this.onTap});

  final TrainingMenu menu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lsd = menu.segments.where((s) => s.paceRange != null).firstOrNull;
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
        leading: Icon(_MenuKind.of(menu).icon, color: theme.colorScheme.onSurfaceVariant),
        title: Text(menu.name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (menu.description.isNotEmpty) Text(menu.description, style: muted),
            if (lsd != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '目標 ${formatPace(lsd.paceRange!.fastest)}〜${formatPace(lsd.paceRange!.slowest)}/km',
                  style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
        trailing: Icon(Icons.play_circle_fill, size: 32, color: theme.colorScheme.primary),
        onTap: onTap,
      ),
    );
  }
}

enum _IntervalType { time, distance }

class _CustomIntervalSheet extends StatefulWidget {
  const _CustomIntervalSheet();

  @override
  State<_CustomIntervalSheet> createState() => _CustomIntervalSheetState();
}

class _CustomIntervalSheetState extends State<_CustomIntervalSheet> {
  _IntervalType _type = _IntervalType.time;
  int _runSec = 60;
  int _walkSec = 120;
  int _runMeters = 200;
  int _walkMeters = 100;
  int _repeats = 8;
  bool _warmup = true;

  static const _secSteps = [15, 30, 45, 60, 90, 120, 180, 240, 300, 420, 600];
  static const _meterSteps = [50, 100, 150, 200, 300, 400, 500, 800, 1000];

  String _secText(int s) => s < 60 ? '$s秒' : (s % 60 == 0 ? '${s ~/ 60}分' : '${s ~/ 60}分${s % 60}秒');

  @override
  Widget build(BuildContext context) {
    final isTime = _type == _IntervalType.time;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('インターバルを組む', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          SegmentedButton<_IntervalType>(
            segments: const [
              ButtonSegment(value: _IntervalType.time, label: Text('時間で切り替え')),
              ButtonSegment(value: _IntervalType.distance, label: Text('距離で切り替え')),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 8),
          if (isTime) ...[
            _StepRow(
              label: 'ウォーク',
              value: _secText(_walkSec),
              onMinus: () => setState(() => _walkSec = _step(_secSteps, _walkSec, -1)),
              onPlus: () => setState(() => _walkSec = _step(_secSteps, _walkSec, 1)),
            ),
            _StepRow(
              label: 'ラン',
              value: _secText(_runSec),
              onMinus: () => setState(() => _runSec = _step(_secSteps, _runSec, -1)),
              onPlus: () => setState(() => _runSec = _step(_secSteps, _runSec, 1)),
            ),
          ] else ...[
            _StepRow(
              label: 'ラン',
              value: '${_runMeters}m',
              onMinus: () => setState(() => _runMeters = _step(_meterSteps, _runMeters, -1)),
              onPlus: () => setState(() => _runMeters = _step(_meterSteps, _runMeters, 1)),
            ),
            _StepRow(
              label: 'ウォーク',
              value: '${_walkMeters}m',
              onMinus: () => setState(() => _walkMeters = _step(_meterSteps, _walkMeters, -1)),
              onPlus: () => setState(() => _walkMeters = _step(_meterSteps, _walkMeters, 1)),
            ),
          ],
          _StepRow(
            label: '回数',
            value: '$_repeats 回',
            onMinus: _repeats > 1 ? () => setState(() => _repeats--) : null,
            onPlus: _repeats < 30 ? () => setState(() => _repeats++) : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('ウォームアップ・クールダウン（各5分歩く）'),
            value: _warmup,
            onChanged: (v) => setState(() => _warmup = v),
          ),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () {
              final warm = _warmup ? 300 : 0;
              final menu = isTime
                  ? TrainingMenu.timeInterval(
                      id: 'custom',
                      walkSec: _walkSec,
                      runSec: _runSec,
                      repeats: _repeats,
                      warmupSec: warm,
                      cooldownSec: warm,
                    )
                  : TrainingMenu.distanceInterval(
                      id: 'custom',
                      runMeters: _runMeters,
                      walkMeters: _walkMeters,
                      repeats: _repeats,
                      warmupSec: warm,
                      cooldownSec: warm,
                    );
              Navigator.of(context).pop(menu);
            },
            child: const Text('このメニューではじめる'),
          ),
        ],
      ),
    );
  }

  static int _step(List<int> steps, int current, int dir) {
    final i = steps.indexOf(current);
    final next = (i < 0 ? 0 : i + dir).clamp(0, steps.length - 1);
    return steps[next];
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.label, required this.value, this.onMinus, this.onPlus});

  final String label;
  final String value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 72, child: Text(label, style: Theme.of(context).textTheme.titleMedium)),
        IconButton.outlined(onPressed: onMinus, icon: const Icon(Icons.remove)),
        Expanded(
          child: Text(value, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
        ),
        IconButton.outlined(onPressed: onPlus, icon: const Icon(Icons.add)),
      ],
    );
  }
}
