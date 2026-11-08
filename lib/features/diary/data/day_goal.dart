import 'dart:math' as math;

enum GoalMode {
  cut('Cut'),
  maintain('Maintain'),
  bulk('Bulk');

  const GoalMode(this.label);

  final String label;

  static GoalMode parse(Object? value) => GoalMode.values.firstWhere(
    (mode) => mode.name == value,
    orElse: () => GoalMode.maintain,
  );
}

enum GoalResult { hit, near, miss }

class DayGoal {
  const DayGoal({
    required this.calories,
    required this.protein,
    required this.mode,
    required this.tolerance,
  });

  final int calories;
  final int protein;
  final GoalMode mode;
  final int tolerance;
}

GoalResult evaluateGoal(DayGoal goal, double calories, double protein) {
  final band = goal.calories * goal.tolerance / 100;
  final difference = calories - goal.calories;
  final outside = switch (goal.mode) {
    GoalMode.cut => math.max(0.0, difference - band),
    GoalMode.maintain => math.max(0.0, difference.abs() - band),
    GoalMode.bulk => math.max(0.0, -difference - band),
  };
  final proteinMet = goal.protein <= 0 || protein >= goal.protein;
  if (outside == 0 && proteinMet) return GoalResult.hit;
  final proteinClose = goal.protein <= 0 || protein >= goal.protein * 0.9;
  return outside <= band && proteinClose ? GoalResult.near : GoalResult.miss;
}
