import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data/app_settings.dart';
import '../domain/pace.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return settings.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('設定を読み込めませんでした\n$e')),
      data: (s) {
        final notifier = ref.read(settingsProvider.notifier);
        void save(AppSettings next) => notifier.save(next);
        return ListView(
          children: [
            const _Header('ランとウォークの分け方'),
            _PaceSliderTile(
              title: 'これより速ければラン',
              subtitle: '遅いペースはウォークとして距離を分けます',
              value: s.runThresholdSecPerKm,
              min: 360,
              max: 900,
              onChanged: (v) => save(s.copyWith(runThresholdSecPerKm: v)),
            ),
            const _Header('ペースの通知'),
            SwitchListTile(
              title: const Text('ペースが外れたらバイブで知らせる'),
              subtitle: const Text('速すぎ：短く2回、遅すぎ：長く1回'),
              value: s.paceAlertsEnabled,
              onChanged: (v) => save(s.copyWith(paceAlertsEnabled: v)),
            ),
            _PaceSliderTile(
              title: 'ラン区間の目標（速いほう）',
              subtitle: 'これより速いと知らせます',
              value: s.runPaceFastest,
              min: 180,
              max: s.runPaceSlowest - 15,
              enabled: s.paceAlertsEnabled,
              onChanged: (v) => save(s.copyWith(runPaceFastest: v)),
            ),
            _PaceSliderTile(
              title: 'ラン区間の目標（遅いほう）',
              subtitle: 'これより遅いと知らせます',
              value: s.runPaceSlowest,
              min: s.runPaceFastest + 15,
              max: 900,
              enabled: s.paceAlertsEnabled,
              onChanged: (v) => save(s.copyWith(runPaceSlowest: v)),
            ),
            SwitchListTile(
              title: const Text('フリーでもペースを知らせる'),
              value: s.paceAlertsInFree,
              onChanged: s.paceAlertsEnabled ? (v) => save(s.copyWith(paceAlertsInFree: v)) : null,
            ),
            SwitchListTile(
              title: const Text('区間の切り替えを知らせる'),
              subtitle: const Text('インターバルで次の区間に移ったとき：短く3回'),
              value: s.segmentAlertsEnabled,
              onChanged: (v) => save(s.copyWith(segmentAlertsEnabled: v)),
            ),
            const _Header('ヘルスケア'),
            SwitchListTile(
              title: const Text('終了した記録をヘルスケアに書き込む'),
              subtitle: const Text('iPhone はヘルスケア、Android はヘルスコネクト'),
              value: s.healthSyncEnabled,
              onChanged: (v) => save(s.copyWith(healthSyncEnabled: v)),
            ),
            ListTile(
              title: const Text('ヘルスケアの許可を確認する'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final health = ref.read(healthServiceProvider);
                final messenger = ScaffoldMessenger.of(context);
                if (!await health.isAvailable()) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: const Text('ヘルスコネクトが見つかりません'),
                      action: SnackBarAction(label: '入れる', onPressed: health.install),
                    ),
                  );
                  return;
                }
                final ok = await health.requestAuthorization();
                messenger.showSnackBar(SnackBar(content: Text(ok ? '許可を確認しました' : '許可されませんでした')));
              },
            ),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
  );
}

/// ペースを 15 秒刻みで選ぶスライダー。
class _PaceSliderTile extends StatefulWidget {
  const _PaceSliderTile({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.subtitle,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final double value;
  final double min;
  final double max;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  State<_PaceSliderTile> createState() => _PaceSliderTileState();
}

class _PaceSliderTileState extends State<_PaceSliderTile> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final value = (_dragging ?? widget.value).clamp(widget.min, widget.max);
    final divisions = ((widget.max - widget.min) / 15).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          enabled: widget.enabled,
          title: Text(widget.title),
          subtitle: widget.subtitle == null ? null : Text(widget.subtitle!),
          trailing: Text('${formatPace(value)}/km', style: Theme.of(context).textTheme.titleMedium),
        ),
        Slider(
          value: value,
          min: widget.min,
          max: widget.max,
          divisions: divisions > 0 ? divisions : null,
          label: formatPace(value),
          onChanged: widget.enabled ? (v) => setState(() => _dragging = v) : null,
          onChangeEnd: widget.enabled
              ? (v) {
                  setState(() => _dragging = null);
                  widget.onChanged(v);
                }
              : null,
        ),
      ],
    );
  }
}
