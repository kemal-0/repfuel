import 'package:custom_tracker/shared/widgets/chart_style.dart';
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

  static const _maxDots = 20;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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
    final span = spots.last.x;

    var minY = series.first.value;
    var maxY = series.first.value;
    for (final point in series) {
      if (point.value < minY) minY = point.value;
      if (point.value > maxY) maxY = point.value;
    }
    final scale = niceScale(minY, maxY);

    return LineChart(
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
                  '${spot.y.toStringAsFixed(1)} $unit\n'
                  '${shortDate(origin.add(Duration(days: spot.x.round())))}',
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
            spots: spots,
            color: colors.primary,
            barWidth: 2,
            isStepLineChart: stepped,
            lineChartStepData: const LineChartStepData(
              stepDirection: LineChartStepData.stepDirectionForward,
            ),
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: points.length <= _maxDots,
              getDotPainter: (spot, percent, bar, index) =>
                  FlDotCirclePainter(
                    radius: index < points.length ? 4 : 0,
                    color: colors.primary,
                    strokeWidth: index < points.length ? 2 : 0,
                    strokeColor: colors.surface,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
