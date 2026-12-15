import 'package:flutter/material.dart';

/// ランを表す色。
Color runColor(BuildContext context) => Theme.of(context).colorScheme.primary;

/// ウォークを表す色。
Color walkColor(BuildContext context) => Theme.of(context).colorScheme.tertiary;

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
            Text(label, style: theme.textTheme.labelMedium),
          ],
        ),
        Text(
          value,
          style: (large ? theme.textTheme.headlineSmall : theme.textTheme.titleMedium)?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
