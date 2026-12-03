import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/past_workouts_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:custom_tracker/shared/widgets/calorie_range_slider.dart';
import 'package:custom_tracker/shared/widgets/image_source_sheet.dart';
import 'package:custom_tracker/shared/widgets/weight_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final repository = TrainingRepository(AppDatabase.instance);
  final diary = DiaryRepository(AppDatabase.instance);
  final monday = DateTime(2026, 11, 30);
  final tuesday = DateTime(2026, 12);
  final wednesday = DateTime(2026, 12, 2);

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.deleteDatabase(
      join(await getDatabasesPath(), 'calory_tracker.db'),
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    Units.weight = WeightUnit.kg;
    final db = await AppDatabase.instance.database;
    for (final table in const [
      'set_logs',
      'workouts',
      'exercises',
      'exercise_defs',
      'day_swaps',
      'day_goals',
    ]) {
      await db.delete(table);
    }
    await db.update('program_days', {'name': ''});
  });

  Future<void> plan(int weekday, String name) async {
    final day = (await repository.days())[weekday - 1];
    await repository.saveDay(
      dayId: day.id,
      name: name,
      slots: [
        SlotDraft(
          dayId: day.id,
          name: '$name lift',
          kind: ExerciseKind.weighted,
          sets: 2,
          target: const TargetRange(8, 12),
        ),
      ],
    );
  }

  Future<List<String>> names(DateTime from) async => [
    for (final day in await repository.schedule(from)) day.displayName,
  ];

  group('swapping days', () {
    setUp(() async {
      await plan(1, 'Push');
      await plan(2, 'Pull');
    });

    test('applies to that week only', () async {
      await repository.swapDays(monday, tuesday);
      expect((await names(monday)).take(3), ['Pull', 'Push', 'Rest']);
      expect((await names(DateTime(2026, 12, 7))).take(2), ['Push', 'Pull']);
      expect((await repository.days()).first.displayName, 'Push');
    });

    test('can be chained and swapped back', () async {
      await repository.swapDays(monday, tuesday);
      await repository.swapDays(tuesday, wednesday);
      expect((await names(monday)).take(3), ['Pull', 'Rest', 'Push']);
      await repository.swapDays(tuesday, wednesday);
      await repository.swapDays(monday, tuesday);
      expect((await names(monday)).take(3), ['Push', 'Pull', 'Rest']);
      final db = await AppDatabase.instance.database;
      expect(await db.query('day_swaps'), isEmpty);
    });

    test('moves the rest day target with it', () async {
      final settings = SettingsStore.instance;
      await settings.setCalorieTarget(2500);
      await settings.setRestDayCalories(2000);
      expect((await diary.goalFor(monday)).calories, 2500);
      expect((await diary.goalFor(wednesday)).calories, 2000);
      await repository.swapDays(monday, wednesday);
      expect((await diary.goalFor(monday)).calories, 2000);
      expect((await diary.goalFor(wednesday)).calories, 2500);
      await repository.clearSwaps(monday, DateTime(2026, 12, 6));
      expect((await diary.goalFor(monday)).calories, 2500);
    });
  });

  group('past workouts', () {
    const set = SetLog(kg: 50, amount: 10);

    Future<void> seed() async {
      await plan(1, 'Push');
      final day = (await repository.days()).first;
      final defId = day.exercises.first.defId;
      final workout = await repository.beginWorkout(
        day,
        now: DateTime(2026, 11, 30, 18),
      );
      await repository.logWorkoutSets(workout, defId, [set, set]);
      await repository.saveWorkout(workout.id, now: DateTime(2026, 11, 30, 19));
      await repository.logSession(defId, [set], day: DateTime(2026, 11, 20));
    }

    test('lists saved workouts and older loose sets, newest first', () async {
      await seed();
      final past = await repository.pastWorkouts();
      expect([for (final p in past) p.name], ['Push', 'Logged sets']);
      expect(past.first.duration, const Duration(hours: 1));
      expect(past.first.sets, 2);
      final detail = await repository.pastExercises(past.first);
      expect(detail.single.name, 'Push lift');
      expect(detail.single.session.sets.length, 2);
    });

    test('deleting one leaves the other', () async {
      await seed();
      await repository.deletePastWorkout((await repository.pastWorkouts())[1]);
      final left = await repository.pastWorkouts();
      expect(left.single.name, 'Push');
      await repository.deletePastWorkout(left.single);
      expect(await repository.pastWorkouts(), isEmpty);
    });

    testWidgets('opens a workout from the list', (tester) async {
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      await tester.runAsync(seed);
      await tester.pumpWidget(const MaterialApp(home: PastWorkoutsPage()));
      await settle();
      await tester.tap(find.text('Push'));
      await settle();
      expect(find.text('Push lift'), findsOneWidget);
      expect(find.text('1h 0m'), findsOneWidget);
    });
  });

  group('custom goal', () {
    const goal = DayGoal(
      calories: 2000,
      protein: 0,
      mode: GoalMode.custom,
      tolerance: 5,
      below: 300,
      above: 100,
    );

    test('uses its own range', () {
      expect(goalRange(goal), (1700.0, 2100.0));
      expect(evaluateGoal(goal, 1700, 0), GoalResult.hit);
      expect(evaluateGoal(goal, 2150, 0), GoalResult.near);
      expect(evaluateGoal(goal, 2500, 0), GoalResult.miss);
    });

    test('is kept with the day', () async {
      final settings = SettingsStore.instance;
      await settings.setGoalMode(GoalMode.custom);
      await settings.setGoalRange(300, 100);
      await diary.refreshGoal(monday);
      await settings.setGoalRange(50, 50);
      final stamped = await diary.goalFor(monday);
      expect((stamped.below, stamped.above), (300, 100));
    });

    testWidgets('the slider never leaves out the target', (tester) async {
      (int, int)? last;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CalorieRangeSlider(
              target: 2000,
              below: 150,
              above: 150,
              onChanged: (below, above) => last = (below, above),
            ),
          ),
        ),
      );
      expect(find.text('1850 – 2150 kcal'), findsOneWidget);
      final slider = tester.widget<RangeSlider>(find.byType(RangeSlider));
      slider.onChanged!(const RangeValues(200, 400));
      expect(last, (0, 400));
    });
  });

  group('weight picker', () {
    Future<double? Function()> open(
      WidgetTester tester, {
      double? initial,
      WeightScale scale = WeightScale.body,
    }) async {
      double? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showWeightPicker(
                context,
                title: 'Weight',
                initial: initial,
                scale: scale,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return () => result;
    }

    testWidgets('keeps the value when nothing changes', (tester) async {
      final result = await open(tester, initial: 78.4);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(result(), 78.4);
    });

    testWidgets('scrolling changes the value', (tester) async {
      final result = await open(
        tester,
        initial: 60,
        scale: WeightScale.lifting,
      );
      await tester.drag(
        find.byType(CupertinoPicker).first,
        const Offset(0, -88),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(result(), greaterThan(60));
    });

    testWidgets('typing works and rejects nonsense', (tester) async {
      final result = await open(tester, initial: 70);
      final input = find.byKey(const ValueKey('weight-input'));
      await tester.enterText(input, '0');
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(find.text('Enter a valid weight'), findsOneWidget);
      await tester.enterText(input, '81,35');
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(result(), 81.35);
    });
  });

  testWidgets('a photo can be removed only when there is one', (tester) async {
    String? picked;
    var removable = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                picked = await pickFoodImage(context, removable: removable),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('Remove photo'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    removable = true;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    expect(picked, removedPhoto);
  });
}
