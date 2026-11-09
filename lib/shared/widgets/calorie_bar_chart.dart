import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/widgets/chart_style.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

const _weekdayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class CalorieBarChart extends StatelessWidget {
  const CalorieBarChart({
    super.key,
    required this.endDate,
    required this.caloriesByDay,
    required this.target,
    required this.mode,
    required this.tolerance,
    this.goals = const {},
  });

  final DateTime endDate;
  final Map<String, double> caloriesByDay;
  final double target;
  final GoalMode mode;
  final int tolerance;
  final Map<String, DayGoal> goals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final days = List.generate(
      7,
      (i) => endDate.subtract(Duration(days: 6 - i)),
    );
    final values = days.map((d) => caloriesByDay[dayKey(d)] ?? 0).toList();
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
    );

    Color barColor(int index) {
      final goal = goals[dayKey(days[index])];
      final dayTarget = goal?.calories.toDouble() ?? target;
      final limit = dayTarget * (1 + (goal?.tolerance ?? tolerance) / 100);
      final isOver =
          (goal?.mode ?? mode) != GoalMode.bulk && values[index] > limit;
      return isOver ? colors.error : colors.primary;
    }

    var peak = target;
    for (final value in values) {
      if (value > peak) peak = value;
    }

    return BarChart(
      BarChartData(
        maxY: peak * 1.15,
        alignment: BarChartAlignment.spaceAround,
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => colors.surfaceContainerHigh,
            getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                BarTooltipItem(
                  '${rod.toY.round()} kcal',
                  theme.textTheme.bodySmall ?? const TextStyle(),
                ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < days.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: values[i],
                  width: 14,
                  color: i == days.length - 1
                      ? barColor(i)
                      : barColor(i).withValues(alpha: 0.4),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
              ],
            ),
        ],
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: noAxis,
          topTitles: noAxis,
          rightTitles: noAxis,
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index < 0 || index >= days.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _weekdayLabels[days[index].weekday - 1],
                    style: labelStyle,
                  ),
                );
              },
            ),
          ),
        ),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            HorizontalLine(
              y: target,
              color: colors.outline,
              strokeWidth: 1,
              dashArray: const [4, 4],
              label: HorizontalLineLabel(
                show: true,
                alignment: Alignment.topRight,
                style: labelStyle,
                labelResolver: (line) => '${line.y.round()}',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
