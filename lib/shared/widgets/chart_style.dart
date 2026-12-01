import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class NiceScale {
  const NiceScale(this.min, this.max, this.step);
  final double min;
  final double max;
  final double step;
}

NiceScale niceScale(double low, double high) {
  final span = math.max(high - low, 0.5);
  final rough = span / 3;
  final magnitude = math.pow(10, (math.log(rough) / math.ln10).floor());
  final normalized = rough / magnitude;
  final factor = normalized <= 1
      ? 1
      : normalized <= 2
      ? 2
      : normalized <= 5
      ? 5
      : 10;
  final step = (factor * magnitude).toDouble();
  return NiceScale(
    (low / step).floor() * step,
    (high / step).ceil() * step,
    step,
  );
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String shortDate(DateTime date) => '${date.day} ${_months[date.month - 1]}';

Color macroColor(Brightness brightness, int index) =>
    (brightness == Brightness.dark ? _macroDark : _macroLight)[index];

const _macroLight = [Color(0xFF2A6FBB), Color(0xFFC2701A), Color(0xFF2E9E83)];
const _macroDark = [Color(0xFF5A96D4), Color(0xFFBE7A2C), Color(0xFF3FA88A)];

const noAxis = AxisTitles(sideTitles: SideTitles(showTitles: false));

FlGridData chartGrid(ThemeData theme, double step) => FlGridData(
  drawVerticalLine: false,
  horizontalInterval: step,
  getDrawingHorizontalLine: (_) =>
      FlLine(color: theme.colorScheme.outlineVariant, strokeWidth: 1),
);

AxisTitles valueAxis(ThemeData theme, NiceScale scale) => AxisTitles(
  sideTitles: SideTitles(
    showTitles: true,
    reservedSize: 40,
    interval: scale.step,
    getTitlesWidget: (value, meta) => SideTitleWidget(
      meta: meta,
      child: Text(
        scale.step < 1 ? value.toStringAsFixed(1) : value.round().toString(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  ),
);

AxisTitles dateAxis(ThemeData theme, DateTime origin, double span) =>
    AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 26,
        interval: span > 0 ? span / 2 : 1,
        getTitlesWidget: (value, meta) => SideTitleWidget(
          meta: meta,
          fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
          child: Text(
            shortDate(origin.add(Duration(minutes: (value * 1440).round()))),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );

class ChartLegendItem extends StatelessWidget {
  const ChartLegendItem({
    super.key,
    required this.color,
    required this.label,
    this.dashed = false,
    this.dot = false,
  });

  final Color color;
  final String label;
  final bool dashed;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dot)
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          )
        else if (dashed)
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: 4,
                  height: 2,
                  margin: const EdgeInsets.only(right: 2),
                  color: color,
                ),
            ],
          )
        else
          Container(width: 16, height: 2, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
