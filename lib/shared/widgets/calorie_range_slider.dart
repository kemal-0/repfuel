import 'dart:math' as math;

import 'package:flutter/material.dart';

class CalorieRangeSlider extends StatelessWidget {
  const CalorieRangeSlider({
    super.key,
    required this.target,
    required this.below,
    required this.above,
    required this.onChanged,
    this.onChangeEnd,
  });

  static const _step = 25;
  static const _reach = 1000;

  final int target;
  final int below;
  final int above;
  final void Function(int below, int above) onChanged;
  final VoidCallback? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lowest = math.min(_reach, (target * 0.8) ~/ _step * _step);
    final low = math.min(below, lowest);
    final high = math.min(above, _reach);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Calorie range', style: theme.textTheme.titleSmall),
            ),
            Text(
              '${target - low} – ${target + high} kcal',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        RangeSlider(
          min: -lowest.toDouble(),
          max: _reach.toDouble(),
          divisions: (lowest + _reach) ~/ _step,
          values: RangeValues(-low.toDouble(), high.toDouble()),
          labels: RangeLabels('${target - low}', '${target + high}'),
          onChanged: (values) => onChanged(
            math.max(0, -values.start.round()),
            math.max(0, values.end.round()),
          ),
          onChangeEnd: (_) => onChangeEnd?.call(),
        ),
      ],
    );
  }
}
