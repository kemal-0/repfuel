import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class ProgressPoint {
  const ProgressPoint(this.day, this.value);
  final DateTime day;
  final double value;
}

class ProgressChart extends StatelessWidget {
  const ProgressChart({
    super.key,
    required this.points,
    required this.unit,
    this.emptyLabel = 'Nothing logged yet',
    this.stepped = false,
    this.extendToToday = false,
  });

  final List<ProgressPoint> points;
  final String unit;
  final String emptyLabel;
  final bool stepped;
  final bool extendToToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (points.isEmpty) {
      return Center(child: Text(emptyLabel));
    }
    final series = [...points];
    if (extendToToday) {
      final today = DateTime.now();
      final last = series.last;
      if (today.difference(last.day).inDays >= 1) {
        series.add(ProgressPoint(today, last.value));
      }
    }

    final origin = series.first.day;
    final spots = [
      for (final point in series)
        FlSpot(
          point.day.difference(origin).inDays.toDouble(),
          point.value,
        ),
    ];
    final singlePoint = spots.length == 1;

    var minY = series.first.value;
    var maxY = series.first.value;
    for (final point in series) {
      if (point.value < minY) minY = point.value;
      if (point.value > maxY) maxY = point.value;
    }
    final pad = ((maxY - minY) * 0.2).clamp(0.5, 20.0);
    final low = minY - pad;
    final high = maxY + pad;

    return LineChart(
      LineChartData(
        minY: low,
        maxY: high,
        minX: singlePoint ? -1 : null,
        maxX: singlePoint ? 1 : null,
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final spot in spots)
                LineTooltipItem(
                  '${spot.y.toStringAsFixed(1)} $unit',
                  theme.textTheme.bodySmall ?? const TextStyle(),
                ),
            ],
          ),
        ),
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
              interval: (high - low) / 4,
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
            spots: spots,
            color: theme.colorScheme.primary,
            barWidth: 2.5,
            isCurved: !stepped,
            isStepLineChart: stepped,
            preventCurveOverShooting: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, bar, index) =>
                  FlDotCirclePainter(
                    radius: 3,
                    color: theme.colorScheme.primary,
                    strokeWidth: 0,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
