import 'package:flutter/material.dart';

// ラン／ウォークの色は、テーマの色（緑系の primary と青緑系の tertiary）から取ると色味が近く、
// 詳細のペースの推移などで見分けにくかった。そのため色相の離れたオレンジと青に固定する。
// オレンジと青は、色覚の型による見え方の違いがあっても区別しやすい組み合わせとして選んでいる。

/// ランを表す色。
Color runColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFFFF9F43) : const Color(0xFFE8590C);

/// ウォークを表す色。
Color walkColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF5DADF5) : const Color(0xFF1971C2);

/// ラベルと値を縦に並べた小さな表示。
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.color, this.large = false});

  final String label;
  final String value;
  final Color? color;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (color != null) ...[
              Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 4),
            ],
            Text(label, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
        // 値は途中で折り返すと「11:14/」と「km」のように単位が離れて読みにくいため、幅が足りないときは縮めて 1 行に収める。
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: (large ? theme.textTheme.headlineSmall : theme.textTheme.titleMedium)?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
