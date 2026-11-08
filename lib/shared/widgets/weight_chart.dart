import 'package:custom_tracker/shared/models/weight_entry.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class WeightChart extends StatelessWidget {
  const WeightChart({
    super.key,
    required this.entries,
    required this.trend,
    this.goalWeight,
  });

  final List<WeightEntry> entries;
  final List<double> trend;
  final double? goalWeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (entries.isEmpty) {
      return const Center(child: Text('No weigh-ins yet'));
    }

    final origin = entries.first.loggedAt;
    double xOf(DateTime date) =>
        date.difference(origin).inMinutes / (60 * 24).toDouble();

    final rawSpots = [
      for (final entry in entries) FlSpot(xOf(entry.loggedAt), entry.kg),
    ];
    final trendSpots = [
      for (var i = 0; i < trend.length; i++)
        FlSpot(xOf(entries[i].loggedAt), trend[i]),
    ];

    var minY = entries.first.kg;
    var maxY = entries.first.kg;
    for (final entry in entries) {
      if (entry.kg < minY) minY = entry.kg;
      if (entry.kg > maxY) maxY = entry.kg;
    }
    if (goalWeight != null) {
      if (goalWeight! < minY) minY = goalWeight!;
      if (goalWeight! > maxY) maxY = goalWeight!;
    }
    final pad = ((maxY - minY) * 0.15).clamp(0.5, 5.0);

    return LineChart(
      LineChartData(
        minY: minY - pad,
        maxY: maxY + pad,
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: ((maxY + pad) - (minY - pad)) / 4,
              getTitlesWidget: (value, meta) {
                if (value <= meta.min || value >= meta.max) {
                  return const SizedBox.shrink();
                }
                return Text(
                  value.toStringAsFixed(1),
                  style: theme.textTheme.bodySmall,
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: rawSpots,
            color: theme.colorScheme.primary.withValues(alpha: 0.35),
            barWidth: 0,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, bar, index) =>
                  FlDotCirclePainter(
                    radius: 2.5,
                    color: theme.colorScheme.primary.withValues(alpha: 0.5),
                    strokeWidth: 0,
                  ),
            ),
          ),
          LineChartBarData(
            spots: trendSpots,
            color: theme.colorScheme.primary,
            barWidth: 2.5,
            isCurved: true,
            preventCurveOverShooting: true,
            dotData: const FlDotData(show: false),
          ),
        ],
        extraLinesData: goalWeight == null
            ? const ExtraLinesData()
            : ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: goalWeight!,
                    color: theme.colorScheme.tertiary,
                    strokeWidth: 1.5,
                    dashArray: const [6, 4],
                  ),
                ],
              ),
      ),
    );
  }
}
