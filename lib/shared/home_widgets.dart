import 'dart:convert';

import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:home_widget/home_widget.dart';

class WorkoutWidgetText {
  const WorkoutWidgetText({
    required this.title,
    required this.subtitle,
    required this.exercises,
  });

  final String title;
  final String subtitle;
  final String exercises;
}

class DietWidgetText {
  const DietWidgetText({
    required this.calories,
    required this.protein,
    required this.remaining,
    required this.headline,
    required this.headlineLabel,
    required this.caloriesPercent,
    required this.proteinPercent,
    required this.over,
  });

  final String calories;
  final String protein;
  final String remaining;
  final String headline;
  final String headlineLabel;
  final int caloriesPercent;
  final int proteinPercent;
  final bool over;
}

int _percent(num value, int target) =>
    target <= 0 ? 0 : (value * 100 / target).round().clamp(0, 100);

WorkoutWidgetText workoutWidgetText(ProgramDay? day, int weekday) {
  final name = day?.name.trim() ?? '';
  final list = day?.exercises ?? const <Exercise>[];
  final weekdayName = weekdayNames[weekday - 1];
  if (list.isEmpty) {
    return WorkoutWidgetText(
      title: name.isEmpty ? 'Rest' : name,
      subtitle: weekdayName,
      exercises: '[]',
    );
  }
  final items = [
    for (final e in list)
      {
        'n': e.name,
        's': e.scheme,
        if (e.current != null)
          'w': '${trimNumber(e.kind.display(e.current!))} ${e.kind.chartUnit}',
      },
  ];
  return WorkoutWidgetText(
    title: name.isEmpty ? weekdayName : name,
    subtitle: '$weekdayName  ·  ${list.length} exercises',
    exercises: jsonEncode(items),
  );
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
  final hasTarget = calorieTarget > 0;
  return DietWidgetText(
    headline: _grouped(hasTarget ? left.abs() : eaten),
    headlineLabel: !hasTarget
        ? 'kcal eaten'
        : left >= 0
        ? 'kcal left'
        : 'kcal over',
    caloriesPercent: _percent(eaten, calorieTarget),
    proteinPercent: _percent(eatenProtein, proteinTarget),
    over: hasTarget && left < 0,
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

  static Future<void> _saveDiet(String suffix, DietWidgetText text) async {
    await HomeWidget.saveWidgetData('diet_calories$suffix', text.calories);
    await HomeWidget.saveWidgetData('diet_protein$suffix', text.protein);
    await HomeWidget.saveWidgetData('diet_remaining$suffix', text.remaining);
    await HomeWidget.saveWidgetData('diet_headline$suffix', text.headline);
    await HomeWidget.saveWidgetData(
      'diet_headline_label$suffix',
      text.headlineLabel,
    );
    await HomeWidget.saveWidgetData(
      'diet_calories_pct$suffix',
      text.caloriesPercent,
    );
    await HomeWidget.saveWidgetData(
      'diet_protein_pct$suffix',
      text.proteinPercent,
    );
    await HomeWidget.saveWidgetData('diet_over$suffix', text.over);
  }

  static Future<void> sync() async {
    try {
      final now = DateTime.now();
      final days = await _training.days();
      for (var weekday = 1; weekday <= 7; weekday++) {
        final day = days.where((d) => d.weekday == weekday).firstOrNull;
        final workout = workoutWidgetText(day, weekday);
        await HomeWidget.saveWidgetData(
          'workout_title_$weekday',
          workout.title,
        );
        await HomeWidget.saveWidgetData(
          'workout_subtitle_$weekday',
          workout.subtitle,
        );
        await HomeWidget.saveWidgetData(
          'workout_exercises_$weekday',
          workout.exercises,
        );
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
      await _saveDiet('', diet);
      await _saveDiet('_empty', empty);
      await HomeWidget.updateWidget(
        qualifiedAndroidName: '$_package.WorkoutWidgetProvider',
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName: '$_package.DietWidgetProvider',
      );
    } catch (_) {}
  }
}
