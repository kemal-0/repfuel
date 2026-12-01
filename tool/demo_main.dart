import 'dart:io';
import 'dart:math';

import 'package:custom_tracker/app/theme_controller.dart';
import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/features/food_ai/reveal_page.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/weight/data/weight_repository.dart';
import 'package:custom_tracker/main.dart' as app;
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/food_category.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';
import 'package:custom_tracker/shared/models/weight_entry.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool('demo_seeded') != true) {
    await _seed();
    await prefs.setBool('demo_seeded', true);
  }
  const screen = String.fromEnvironment('DEMO_SCREEN');
  if (screen == 'reveal') {
    await _reveal();
    return;
  }
  await app.main();
}

Future<void> _reveal() async {
  final themes = ThemeController.instance;
  await themes.load();
  final folder = await getExternalStorageDirectory();
  final photo = File('${folder!.path}/meal.jpg');
  while (!photo.existsSync()) {
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  MealDraftItem item(
    String name,
    double grams,
    Per100 per100,
    MealBox box, {
    FoodCategory? category,
  }) => MealDraftItem(
    name: name,
    base: grams,
    per100: per100,
    category: category,
    box: box,
  );
  final items = [
    item(
      'Pappardelle',
      220,
      const Per100(calories: 157, protein: 5.8, carbs: 30, fat: 1.5),
      const MealBox(photo: 0, left: 0.17, top: 0.28, width: 0.68, height: 0.42),
      category: FoodCategory.grain,
    ),
    item(
      'Beef ragù',
      150,
      const Per100(calories: 180, protein: 14, carbs: 5, fat: 11),
      const MealBox(photo: 0, left: 0.36, top: 0.43, width: 0.28, height: 0.15),
      category: FoodCategory.dish,
    ),
    item(
      'Parsley',
      3,
      const Per100(calories: 36, protein: 3, carbs: 6, fat: 0.8),
      const MealBox(photo: 0, left: 0.62, top: 0.30, width: 0.12, height: 0.06),
      category: FoodCategory.vegetable,
    ),
  ];
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: themes.palette.theme(Brightness.dark),
      home: RevealPage(photos: [photo], items: items),
    ),
  );
}

final _random = Random(7);

double _jitter(double value, double spread) =>
    value + (_random.nextDouble() * 2 - 1) * spread;

Future<void> _seed() async {
  final settings = SettingsStore.instance;
  await settings.setCalorieTarget(2100);
  await settings.setProteinTarget(140);
  await settings.setGoalMode(GoalMode.cut);
  await settings.setGoalTolerance(5);
  await settings.setGoalWeight(78);
  await settings.setSetupDone(true);

  final foods = await _seedFoods();
  await _seedDiary(foods);
  await _seedWeights();
  await _seedTraining();
}

Future<Map<String, Food>> _seedFoods() async {
  final repository = FoodSearchRepository(AppDatabase.instance);
  Food food(
    String name,
    double kcal,
    double p,
    double c,
    double f,
    FoodCategory category, {
    double? piece,
    double? cup,
    FoodBasis basis = FoodBasis.grams,
  }) => Food(
    name: name,
    caloriesPer100g: kcal,
    proteinPer100g: p,
    carbsPer100g: c,
    fatPer100g: f,
    source: FoodSource.user,
    category: category,
    pieceSize: piece,
    cupGrams: cup,
    basis: basis,
  );

  final drafts = [
    food('Rolled oats', 379, 13, 68, 6.5, FoodCategory.grain, cup: 80),
    food('Greek yogurt', 97, 9, 3.9, 5, FoodCategory.dairy),
    food('Banana', 89, 1.1, 23, 0.3, FoodCategory.fruit, piece: 118),
    food('Chicken breast', 165, 31, 0, 3.6, FoodCategory.poultry),
    food('White rice', 130, 2.7, 28, 0.3, FoodCategory.grain, cup: 160),
    food('Broccoli', 35, 2.4, 7, 0.4, FoodCategory.vegetable),
    food('Olive oil', 884, 0, 0, 100, FoodCategory.fat),
    food('Whey protein', 400, 80, 8, 6, FoodCategory.supplement),
    food('Almonds', 579, 21, 22, 50, FoodCategory.nuts),
    food('Salmon', 208, 20, 0, 13, FoodCategory.fish),
    food('Sweet potato', 86, 1.6, 20, 0.1, FoodCategory.vegetable),
    food('Eggs', 143, 12.6, 0.7, 9.5, FoodCategory.egg, piece: 50),
    food('Whole wheat bread', 247, 13, 41, 3.4, FoodCategory.bread, piece: 35),
    food('Apple', 52, 0.3, 14, 0.2, FoodCategory.fruit, piece: 180),
    food(
      'Milk',
      64,
      3.4,
      4.8,
      3.6,
      FoodCategory.dairy,
      basis: FoodBasis.millilitres,
    ),
  ];
  return {
    for (final draft in drafts) draft.name: await repository.saveCustom(draft),
  };
}

Future<void> _seedDiary(Map<String, Food> foods) async {
  final diary = DiaryRepository(AppDatabase.instance);
  final today = DateTime.now();

  FoodEntry entry(
    DateTime day,
    String meal,
    int hour,
    int minute,
    String name,
    double grams, {
    double? pieces,
  }) {
    final food = foods[name]!;
    return FoodEntry.ofFood(
      food,
      grams: grams,
      loggedAt: DateTime(day.year, day.month, day.day, hour, minute),
      meal: meal,
      enteredAmount: pieces ?? grams,
      enteredUnit: pieces != null
          ? AmountUnit.pieces
          : food.basis == FoodBasis.millilitres
          ? AmountUnit.millilitres
          : AmountUnit.grams,
    );
  }

  for (var back = 14; back >= 0; back--) {
    final day = DateTime(today.year, today.month, today.day - back);
    final scale = back == 0 ? 1.0 : _jitter(1, 0.05);
    double g(double grams) => (grams * scale / 5).round() * 5.0;
    final entries = [
      entry(day, 'Breakfast', 8, 10, 'Rolled oats', g(60)),
      entry(day, 'Breakfast', 8, 10, 'Greek yogurt', g(170)),
      entry(day, 'Breakfast', 8, 12, 'Banana', 118, pieces: 1),
      entry(day, 'Lunch', 13, 0, 'Chicken breast', g(180)),
      entry(day, 'Lunch', 13, 0, 'White rice', g(200)),
      entry(day, 'Lunch', 13, 2, 'Broccoli', g(120)),
      entry(day, 'Lunch', 13, 2, 'Olive oil', 10),
      entry(day, 'Snack', 16, 30, 'Whey protein', 30),
      entry(day, 'Snack', 16, 31, 'Almonds', g(25)),
      if (back > 0) ...[
        entry(day, 'Dinner', 19, 40, 'Salmon', g(150)),
        entry(day, 'Dinner', 19, 40, 'Sweet potato', g(220)),
        if (back.isEven) entry(day, 'Snack', 21, 15, 'Apple', 180, pieces: 1),
      ],
    ];
    await diary.addAll(entries);
  }
}

Future<void> _seedWeights() async {
  final weights = WeightRepository(AppDatabase.instance);
  final today = DateTime.now();
  for (var back = 21; back >= 0; back--) {
    final kg = 82.6 - (21 - back) * 0.08 + _jitter(0, 0.35);
    await weights.log(
      WeightEntry(
        kg: (kg * 10).round() / 10,
        loggedAt: DateTime(today.year, today.month, today.day - back, 7, 30),
      ),
    );
  }
}

Future<void> _seedTraining() async {
  final repository = TrainingRepository(AppDatabase.instance);
  final days = await repository.days();

  SlotDraft slot(
    ProgramDay day,
    String name,
    int sets,
    int min,
    int max, {
    ExerciseKind kind = ExerciseKind.weighted,
    int restMin = 90,
    int restMax = 120,
  }) => SlotDraft(
    dayId: day.id,
    name: name,
    kind: kind,
    sets: sets,
    target: TargetRange(min, max),
    rest: TargetRange(restMin, restMax),
  );

  ProgramDay on(int weekday) => days.firstWhere((d) => d.weekday == weekday);
  final plan = <int, (String, List<SlotDraft> Function(ProgramDay))>{
    DateTime.monday: (
      'Upper',
      (d) => [
        slot(d, 'Incline dumbbell press', 3, 8, 10),
        slot(d, 'Seated cable row', 3, 10, 12),
        slot(d, 'Lateral raise', 3, 12, 15, restMin: 60, restMax: 90),
      ],
    ),
    DateTime.wednesday: (
      'Push',
      (d) => [
        slot(d, 'Bench press', 4, 6, 8, restMin: 120, restMax: 180),
        slot(d, 'Overhead press', 3, 8, 10),
        slot(d, 'Dips', 3, 8, 12, kind: ExerciseKind.bodyweight),
        slot(d, 'Triceps pushdown', 3, 10, 12, restMin: 60, restMax: 90),
      ],
    ),
    DateTime.friday: (
      'Pull',
      (d) => [
        slot(d, 'Pull-ups', 4, 6, 10, kind: ExerciseKind.bodyweight),
        slot(d, 'Barbell row', 4, 8, 10),
        slot(d, 'Biceps curl', 3, 10, 12, restMin: 60, restMax: 90),
      ],
    ),
    DateTime.saturday: (
      'Legs',
      (d) => [
        slot(d, 'Squat', 4, 5, 8, restMin: 150, restMax: 180),
        slot(d, 'Romanian deadlift', 3, 8, 10),
        slot(d, 'Plank', 3, 45, 60, kind: ExerciseKind.isometric),
      ],
    ),
  };
  for (final MapEntry(key: weekday, value: (name, slots)) in plan.entries) {
    final day = on(weekday);
    await repository.saveDay(dayId: day.id, name: name, slots: slots(day));
  }

  final start = <String, double>{
    'Incline dumbbell press': 26,
    'Seated cable row': 55,
    'Lateral raise': 9,
    'Bench press': 75,
    'Overhead press': 45,
    'Triceps pushdown': 30,
    'Barbell row': 65,
    'Biceps curl': 14,
    'Squat': 95,
    'Romanian deadlift': 80,
  };

  final today = DateTime.now();
  final program = await repository.days();
  const finishedToday = bool.fromEnvironment('DEMO_FINISHED');
  for (var back = 28; back >= (finishedToday ? 0 : 1); back--) {
    final date = DateTime(today.year, today.month, today.day - back);
    final day = program.firstWhere((d) => d.weekday == date.weekday);
    if (day.exercises.isEmpty) continue;
    final weeksIn = (28 - back) ~/ 7;
    final began = back == 0
        ? today.subtract(const Duration(minutes: 57))
        : DateTime(date.year, date.month, date.day, 18, 5);
    final workout = await repository.beginWorkout(day, now: began);
    for (final exercise in day.exercises) {
      final base = start[exercise.name];
      final sets = [
        for (var i = 0; i < exercise.sets; i++)
          switch (exercise.kind) {
            ExerciseKind.weighted => SetLog(
              kg: base! + weeksIn * (base >= 60 ? 2.5 : 1),
              amount: (exercise.target.max - i)
                  .clamp(exercise.target.min, exercise.target.max)
                  .toDouble(),
            ),
            ExerciseKind.isometric => SetLog(amount: 45.0 + weeksIn * 5),
            _ => SetLog(
              amount: (exercise.target.min + weeksIn - i ~/ 2).toDouble(),
            ),
          },
      ];
      await repository.logWorkoutSets(workout, exercise.defId, sets);
    }
    await repository.setWorkoutRest(workout.id, 900 + _random.nextInt(300));
    if (back == 0) continue;
    await repository.saveWorkout(
      workout.id,
      now: began.add(Duration(minutes: 52 + _random.nextInt(14))),
    );
  }
}
