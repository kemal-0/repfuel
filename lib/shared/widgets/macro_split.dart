import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/shared/widgets/chart_style.dart';
import 'package:flutter/material.dart';

class MacroSplit extends StatelessWidget {
  const MacroSplit({super.key, required this.totals});

  final DayTotals totals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final proteinKcal = totals.protein * 4;
    final carbsKcal = totals.carbs * 4;
    final fatKcal = totals.fat * 9;
    final sum = proteinKcal + carbsKcal + fatKcal;

    if (sum <= 0) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: Text('Nothing logged in this range')),
      );
    }

    final slices = [
      (label: 'Protein', kcal: proteinKcal, grams: totals.protein),
      (label: 'Carbs', kcal: carbsKcal, grams: totals.carbs),
      (label: 'Fat', kcal: fatKcal, grams: totals.fat),
    ];
    final visible = [
      for (var i = 0; i < slices.length; i++)
        if (slices[i].kcal > 0) i,
    ];

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                for (final i in visible)
                  Expanded(
                    flex: (slices[i].kcal / sum * 1000).round().clamp(1, 1000),
                    child: Container(
                      margin: EdgeInsets.only(right: i == visible.last ? 0 : 2),
                      color: macroColor(theme.brightness, i),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < slices.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: macroColor(theme.brightness, i),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    slices[i].label,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                Text(
                  '${slices[i].grams.round()} g',
                  style: theme.textTheme.bodyMedium,
                ),
                SizedBox(
                  width: 56,
                  child: Text(
                    '${(slices[i].kcal / sum * 100).round()}%',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
