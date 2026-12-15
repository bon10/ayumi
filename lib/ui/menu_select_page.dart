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
    final menus = presetMenus();
    return Scaffold(
      appBar: AppBar(title: const Text('メニューを選ぶ')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          for (final menu in menus)
            _MenuTile(menu: menu, onTap: () => _start(context, ref, menu)),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('インターバルを自分で組む'),
            subtitle: const Text('時間または距離で、ランとウォークの長さと回数を決める'),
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
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.menu, required this.onTap});

  final TrainingMenu menu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = menu.isFree
        ? Icons.all_inclusive
        : menu.segments.any((s) => s.label == 'LSD')
        ? Icons.timelapse
        : menu.segments.any((s) => s.goal == SegmentGoal.distance)
        ? Icons.straighten
        : Icons.timer_outlined;
    final lsd = menu.segments.where((s) => s.paceRange != null).firstOrNull;
    final detail = [
      if (menu.description.isNotEmpty) menu.description,
      if (lsd != null) '目標 ${formatPace(lsd.paceRange!.fastest)}〜${formatPace(lsd.paceRange!.slowest)}/km',
    ].join('\n');
    return ListTile(
      leading: Icon(icon),
      title: Text(menu.name),
      subtitle: detail.isEmpty ? null : Text(detail),
      isThreeLine: detail.contains('\n'),
      trailing: const Icon(Icons.play_circle_outline),
      onTap: onTap,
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
