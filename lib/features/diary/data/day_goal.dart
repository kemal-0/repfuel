import 'dart:math' as math;

import 'package:custom_tracker/shared/day_key.dart';

enum GoalMode {
  cut('Cut'),
  maintain('Maintain'),
  bulk('Bulk'),
  custom('Custom');

  const GoalMode(this.label);

  final String label;

  static GoalMode parse(Object? value) => GoalMode.values.firstWhere(
    (mode) => mode.name == value,
    orElse: () => GoalMode.maintain,
  );
}

enum GoalResult { hit, near, miss }

const cutFloor = 0.6;
const bulkCeiling = 1.5;
const defaultGoalMargin = 150;

int currentStreak(Set<String> days, DateTime today) {
  var day = DateTime(today.year, today.month, today.day);
  if (!days.contains(dayKey(day))) {
    day = DateTime(day.year, day.month, day.day - 1);
  }
  var count = 0;
  while (days.contains(dayKey(day))) {
    count++;
    day = DateTime(day.year, day.month, day.day - 1);
  }
  return count;
}

int bestStreak(Set<String> days) {
  var best = 0;
  for (final key in days) {
    final start = DateTime.parse(key);
    final previous = DateTime(start.year, start.month, start.day - 1);
    if (days.contains(dayKey(previous))) continue;
    var length = 0;
    var day = start;
    while (days.contains(dayKey(day))) {
      length++;
      day = DateTime(day.year, day.month, day.day + 1);
    }
    best = math.max(best, length);
  }
  return best;
}

class DayGoal {
  const DayGoal({
    required this.calories,
    required this.protein,
    required this.mode,
    required this.tolerance,
    this.below = 0,
    this.above = 0,
    this.custom = false,
  });

  final bool custom;
  final int calories;
  final int protein;
  final GoalMode mode;
  final int tolerance;
  final int below;
  final int above;
}

(double, double) goalRange(DayGoal goal) {
  final band = goal.calories * goal.tolerance / 100;
  return switch (goal.mode) {
    GoalMode.cut => (goal.calories * cutFloor, goal.calories + band),
    GoalMode.maintain => (goal.calories - band, goal.calories + band),
    GoalMode.bulk => (goal.calories - band, goal.calories * bulkCeiling),
    GoalMode.custom => (
      math.max(0.0, (goal.calories - goal.below).toDouble()),
      (goal.calories + goal.above).toDouble(),
    ),
  };
}

GoalResult evaluateGoal(DayGoal goal, double calories, double protein) {
  final band = goal.calories * goal.tolerance / 100;
  final (low, high) = goalRange(goal);
  final outside = math.max(0.0, math.max(low - calories, calories - high));
  final proteinMet = goal.protein <= 0 || protein >= goal.protein;
  if (outside == 0 && proteinMet) return GoalResult.hit;
  final proteinClose = goal.protein <= 0 || protein >= goal.protein * 0.9;
  return outside <= band && proteinClose ? GoalResult.near : GoalResult.miss;
}
