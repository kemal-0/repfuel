import 'package:custom_tracker/shared/models/weight_entry.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:custom_tracker/shared/widgets/chart_style.dart';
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
    final colors = theme.colorScheme;
    if (entries.isEmpty) {
      return const Center(child: Text('No weigh-ins yet'));
    }

    final origin = entries.first.loggedAt;
    double xOf(DateTime date) =>
        date.difference(origin).inMinutes / (60 * 24).toDouble();

    final rawSpots = [
      for (final entry in entries)
        FlSpot(xOf(entry.loggedAt), Units.fromKg(entry.kg)),
    ];
    final trendSpots = [
      for (var i = 0; i < trend.length; i++)
        FlSpot(xOf(entries[i].loggedAt), Units.fromKg(trend[i])),
    ];
    final span = rawSpots.last.x;
    final singlePoint = span <= 0;

    final goal = goalWeight == null ? null : Units.fromKg(goalWeight!);
    var minY = rawSpots.first.y;
    var maxY = rawSpots.first.y;
    for (final spot in rawSpots) {
      if (spot.y < minY) minY = spot.y;
      if (spot.y > maxY) maxY = spot.y;
    }
    if (goal != null) {
      if (goal < minY) minY = goal;
      if (goal > maxY) maxY = goal;
    }
    final scale = niceScale(minY, maxY);
    final dots = colors.primary.withValues(alpha: 0.4);

    return Column(
      children: [
        Expanded(
          child: LineChart(
            LineChartData(
              minY: scale.min,
              maxY: scale.max,
              minX: singlePoint ? -1 : 0,
              maxX: singlePoint ? 1 : span,
              gridData: chartGrid(theme, scale.step),
              borderData: FlBorderData(show: false),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => colors.surfaceContainerHigh,
                  getTooltipItems: (touched) => [
                    for (final spot in touched)
                      LineTooltipItem(
                        spot.barIndex == 0
                            ? '${spot.y.toStringAsFixed(1)} ${Units.weight.label}'
                            : 'Trend ${spot.y.toStringAsFixed(1)} ${Units.weight.label}',
                        theme.textTheme.bodySmall ?? const TextStyle(),
                      ),
                  ],
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: noAxis,
                rightTitles: noAxis,
                bottomTitles: dateAxis(theme, origin, span),
                leftTitles: valueAxis(theme, scale),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: rawSpots,
                  color: dots,
                  barWidth: 0,
                  dotData: FlDotData(
                    show: true,
                    getDotPainter: (spot, percent, bar, index) =>
                        FlDotCirclePainter(
                          radius: 3,
                          color: dots,
                          strokeWidth: 0,
                        ),
                  ),
                ),
                LineChartBarData(
                  spots: trendSpots,
                  color: colors.primary,
                  barWidth: 2,
                  isStrokeCapRound: true,
                  dotData: const FlDotData(show: false),
                ),
              ],
              extraLinesData: goal == null
                  ? const ExtraLinesData()
                  : ExtraLinesData(
                      horizontalLines: [
                        HorizontalLine(
                          y: goal,
                          color: colors.tertiary,
                          strokeWidth: 1.5,
                          dashArray: const [6, 4],
                        ),
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          children: [
            ChartLegendItem(color: dots, label: 'Weigh-in', dot: true),
            ChartLegendItem(color: colors.primary, label: '7-day average'),
            if (goal != null)
              ChartLegendItem(
                color: colors.tertiary,
                label: 'Goal',
                dashed: true,
              ),
          ],
        ),
      ],
    );
  }
}
