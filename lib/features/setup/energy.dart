import 'package:custom_tracker/features/diary/data/day_goal.dart';

enum Sex { male, female }

enum ActivityLevel {
  sedentary('Mostly sitting', 'Desk job, little exercise', 1.2, '🪑'),
  light('Lightly active', 'Walks, 1–3 workouts a week', 1.375, '🚶'),
  moderate('Active', '3–5 workouts a week', 1.55, '🏃'),
  high('Very active', '6–7 hard sessions a week', 1.725, '🏋️'),
  athlete('Athlete', 'Twice a day or physical job', 1.9, '🔥');

  const ActivityLevel(this.label, this.detail, this.factor, this.emoji);

  final String label;
  final String detail;
  final double factor;
  final String emoji;
}

double mifflinStJeor({
  required Sex sex,
  required double kg,
  required double cm,
  required int age,
}) => 10 * kg + 6.25 * cm - 5 * age + (sex == Sex.male ? 5 : -161);

int suggestedCalories({
  required double bmr,
  required ActivityLevel activity,
  required GoalMode mode,
}) {
  final tdee = bmr * activity.factor;
  final adjusted = switch (mode) {
    GoalMode.cut => tdee * 0.8,
    GoalMode.maintain || GoalMode.custom => tdee,
    GoalMode.bulk => tdee * 1.1,
  };
  return (adjusted / 10).round() * 10;
}

int suggestedProtein({required double kg, required GoalMode mode}) =>
    (kg * (mode == GoalMode.cut ? 2.0 : 1.8)).round();
