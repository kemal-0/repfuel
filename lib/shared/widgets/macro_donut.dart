import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class MacroDonut extends StatelessWidget {
  const MacroDonut({super.key, required this.totals});

  final DayTotals totals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final proteinKcal = totals.protein * 4;
    final carbsKcal = totals.carbs * 4;
    final fatKcal = totals.fat * 9;
    final sum = proteinKcal + carbsKcal + fatKcal;

    if (sum <= 0) {
      return const Center(child: Text('Nothing logged in this range'));
    }

    final slices = [
      (
        label: 'Protein',
        kcal: proteinKcal,
        grams: totals.protein,
        color: theme.colorScheme.primary,
      ),
      (
        label: 'Carbs',
        kcal: carbsKcal,
        grams: totals.carbs,
        color: theme.colorScheme.tertiary,
      ),
      (
        label: 'Fat',
        kcal: fatKcal,
        grams: totals.fat,
        color: theme.colorScheme.secondary,
      ),
    ];

    return Row(
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              centerSpaceRadius: 36,
              sectionsSpace: 2,
              sections: [
                for (final slice in slices)
                  PieChartSectionData(
                    value: slice.kcal,
                    color: slice.color,
                    radius: 40,
                    title: '${(slice.kcal / sum * 100).round()}%',
                    titleStyle: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final slice in slices)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: slice.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${slice.label}  ${slice.grams.round()} g',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
