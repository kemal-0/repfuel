import 'package:custom_tracker/shared/day_key.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

const _weekdayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class CalorieBarChart extends StatelessWidget {
  const CalorieBarChart({
    super.key,
    required this.endDate,
    required this.caloriesByDay,
    required this.target,
  });

  final DateTime endDate;
  final Map<String, double> caloriesByDay;
  final double target;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = List.generate(
      7,
      (i) => endDate.subtract(Duration(days: 6 - i)),
    );
    final values = days.map((d) => caloriesByDay[dayKey(d)] ?? 0).toList();

    var peak = target;
    for (final value in values) {
      if (value > peak) peak = value;
    }

    return BarChart(
      BarChartData(
        maxY: peak * 1.25,
        alignment: BarChartAlignment.spaceAround,
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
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
                  color: values[i] > target
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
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
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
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
                    style: theme.textTheme.bodySmall,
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
              color: theme.colorScheme.outline,
              strokeWidth: 1,
              dashArray: const [4, 4],
            ),
          ],
        ),
      ),
    );
  }
}
