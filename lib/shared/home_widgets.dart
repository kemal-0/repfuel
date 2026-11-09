import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:home_widget/home_widget.dart';

const maxWidgetExercises = 5;

class WorkoutWidgetText {
  const WorkoutWidgetText({required this.title, required this.body});

  final String title;
  final String body;
}

class DietWidgetText {
  const DietWidgetText({
    required this.calories,
    required this.protein,
    required this.remaining,
  });

  final String calories;
  final String protein;
  final String remaining;
}

WorkoutWidgetText workoutWidgetText(ProgramDay? day, int weekday) {
  final name = day?.name.trim() ?? '';
  final title = name.isEmpty ? weekdayNames[weekday - 1] : name;
  final exercises = day?.exercises ?? const <Exercise>[];
  if (exercises.isEmpty) {
    return WorkoutWidgetText(title: title, body: 'Rest day');
  }
  final lines = [
    for (final e in exercises.take(maxWidgetExercises))
      '${e.name}  ${e.scheme}',
  ];
  final extra = exercises.length - maxWidgetExercises;
  if (extra > 0) lines.add('+$extra more');
  return WorkoutWidgetText(title: title, body: lines.join('\n'));
}

String _grouped(int value) {
  final digits = value.abs().toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return value < 0 ? '-$out' : '$out';
}

DietWidgetText dietWidgetText({
  required double calories,
  required double protein,
  required int calorieTarget,
  required int proteinTarget,
}) {
  final eaten = calories.round();
  final eatenProtein = protein.round();
  final left = calorieTarget - eaten;
  return DietWidgetText(
    calories: calorieTarget > 0
        ? '${_grouped(eaten)} / ${_grouped(calorieTarget)} kcal'
        : '${_grouped(eaten)} kcal',
    protein: proteinTarget > 0
        ? '$eatenProtein / $proteinTarget g protein'
        : '$eatenProtein g protein',
    remaining: calorieTarget <= 0
        ? ''
        : left >= 0
        ? '${_grouped(left)} kcal left'
        : '${_grouped(-left)} kcal over',
  );
}

class HomeWidgets {
  const HomeWidgets._();

  static const _package = 'com.example.custom_tracker';
  static final _diary = DiaryRepository(AppDatabase.instance);
  static final _training = TrainingRepository(AppDatabase.instance);

  static Future<void> sync() async {
    try {
      final now = DateTime.now();
      final days = await _training.days();
      for (var weekday = 1; weekday <= 7; weekday++) {
        final day = days.where((d) => d.weekday == weekday).firstOrNull;
        final workout = workoutWidgetText(day, weekday);
        await HomeWidget.saveWidgetData('workout_title_$weekday', workout.title);
        await HomeWidget.saveWidgetData('workout_body_$weekday', workout.body);
      }
      final totals = await _diary.totalsForDay(now);
      final settings = SettingsStore.instance;
      final calorieTarget = await settings.calorieTarget();
      final proteinTarget = await settings.proteinTarget();
      final diet = dietWidgetText(
        calories: totals.calories,
        protein: totals.protein,
        calorieTarget: calorieTarget,
        proteinTarget: proteinTarget,
      );
      final empty = dietWidgetText(
        calories: 0,
        protein: 0,
        calorieTarget: calorieTarget,
        proteinTarget: proteinTarget,
      );
      await HomeWidget.saveWidgetData('diet_day', dayKey(now));
      await HomeWidget.saveWidgetData('diet_calories', diet.calories);
      await HomeWidget.saveWidgetData('diet_protein', diet.protein);
      await HomeWidget.saveWidgetData('diet_remaining', diet.remaining);
      await HomeWidget.saveWidgetData('diet_calories_empty', empty.calories);
      await HomeWidget.saveWidgetData('diet_protein_empty', empty.protein);
      await HomeWidget.saveWidgetData('diet_remaining_empty', empty.remaining);
      await HomeWidget.updateWidget(
        qualifiedAndroidName: '$_package.WorkoutWidgetProvider',
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName: '$_package.DietWidgetProvider',
      );
    } catch (_) {}
  }
}
