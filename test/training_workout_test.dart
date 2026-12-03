import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/workout_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void enterWeight(WidgetTester tester, Finder field, String text) =>
    tester.widget<TextField>(field).controller!.text = text;

void main() {
  final repository = TrainingRepository(AppDatabase.instance);

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.deleteDatabase(
      join(await getDatabasesPath(), 'calory_tracker.db'),
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final db = await AppDatabase.instance.database;
    await db.delete('set_logs');
    await db.delete('workouts');
    await db.delete('exercises');
    await db.delete('exercise_defs');
    await db.update('program_days', {'name': ''});
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<T> real<T>(WidgetTester tester, Future<T> Function() body) async =>
      (await tester.runAsync(body)) as T;

  SlotDraft slot(int dayId, String name, {int sets = 2}) => SlotDraft(
    dayId: dayId,
    name: name,
    kind: ExerciseKind.weighted,
    sets: sets,
    target: const TargetRange(8, 12),
    rest: const TargetRange(60, 90),
  );

  Future<ProgramDay> plan(List<String> names, {int sets = 2}) async {
    final seeded = (await repository.days()).first;
    await repository.saveDay(
      dayId: seeded.id,
      name: 'Push',
      slots: [for (final name in names) slot(seeded.id, name, sets: sets)],
    );
    return (await repository.days()).first;
  }

  const set = SetLog(kg: 50, amount: 10);

  group('workout lifecycle', () {
    test('save keeps the sets and stamps the workout', () async {
      final day = await plan(['Bench']);
      final workout = await repository.beginWorkout(day);
      final defId = day.exercises.first.defId;
      await repository.logWorkoutSets(workout, defId, [set, set]);
      await repository.saveWorkout(workout.id);

      final saved = await repository.activeWorkout();
      expect(saved, isNull);
      expect((await repository.sessions(defId)).single.sets.length, 2);
      final db = await AppDatabase.instance.database;
      final row = (await db.query('workouts')).single;
      expect(row['saved'], 1);
      expect(row['ended_at'], isNotNull);
    });

    test('discard removes the workout and its sets', () async {
      final day = await plan(['Bench']);
      final workout = await repository.beginWorkout(day);
      final defId = day.exercises.first.defId;
      await repository.logWorkoutSets(workout, defId, [set]);
      await repository.discardWorkout(workout.id);

      expect(await repository.sessions(defId), isEmpty);
      final db = await AppDatabase.instance.database;
      expect(await db.query('workouts'), isEmpty);
      expect(await db.query('set_logs'), isEmpty);
    });

    test('an unfinished workout is resumed, not duplicated', () async {
      final day = await plan(['Bench']);
      final first = await repository.beginWorkout(day);
      final again = await repository.beginWorkout(day);
      expect(again.id, first.id);
      expect((await repository.activeWorkout())!.id, first.id);
    });

    test('a stale unfinished workout is closed on the next start', () async {
      final day = await plan(['Bench']);
      final defId = day.exercises.first.defId;
      final old = await repository.beginWorkout(
        day,
        now: DateTime(2026, 1, 5, 18),
      );
      await repository.logWorkoutSets(old, defId, [set]);
      final fresh = await repository.beginWorkout(day);
      expect(fresh.id, isNot(old.id));
      final db = await AppDatabase.instance.database;
      final row = (await db.query(
        'workouts',
        where: 'id = ?',
        whereArgs: [old.id],
      )).single;
      expect(row['saved'], 1);
      expect(row['ended_at'], isNotNull);
    });

    test('last set time comes from the workout sets', () async {
      final day = await plan(['Bench']);
      final workout = await repository.beginWorkout(day);
      expect(await repository.lastSetAt(workout.id), isNull);
      await repository.logWorkoutSets(workout, day.exercises.first.defId, [
        set,
      ]);
      expect(await repository.lastSetAt(workout.id), isNotNull);
    });

    test('weight steps are stored per exercise', () async {
      final day = await plan(['Squat', 'Curl']);
      expect((await repository.defsWithoutStep()).length, 2);
      final squat = day.exercises.first.defId;
      await repository.setWeightStep(squat, 5);
      final missing = await repository.defsWithoutStep();
      expect(missing.single.name, 'Curl');
      final reloaded = (await repository.days()).first.exercises.first;
      expect(reloaded.weightStep, 5);
    });

    test('rest days need a split', () async {
      final db = await AppDatabase.instance.database;
      final monday = DateTime(2026, 3, 2);
      expect(await DiaryRepository.isRestDay(db, monday), isFalse);
      final day = await plan(['Bench']);
      final planned = DateTime(2026, 3, 2 + (day.weekday - 1));
      expect(await DiaryRepository.isRestDay(db, planned), isFalse);
      expect(
        await DiaryRepository.isRestDay(
          db,
          planned.add(const Duration(days: 1)),
        ),
        isTrue,
      );
    });

    test('duration history only compares identical plans', () async {
      final day = await plan(['Bench', 'Row']);
      final db = await AppDatabase.instance.database;
      Future<void> saved(String signature, int minutes) =>
          db.insert('workouts', {
            'day': '2026-01-01',
            'weekday': 1,
            'signature': signature,
            'started_at': 0,
            'ended_at': minutes * 60000,
            'saved': 1,
          });
      await saved(day.signature, 40);
      await saved(day.signature, 60);
      await saved('1,2,3', 10);
      await db.insert('workouts', {
        'day': '2026-01-02',
        'weekday': 1,
        'signature': day.signature,
        'started_at': 0,
        'ended_at': 600000,
        'saved': 0,
      });

      final history = await repository.durationHistory(day.signature);
      expect(history!.count, 2);
      expect(history.average, const Duration(minutes: 50));
      expect(await repository.durationHistory('9,9'), isNull);
    });
  });

  group('unsaved sets', () {
    test(
      'stay out of history and stats unless the workout is active',
      () async {
        final day = await plan(['Bench']);
        final defId = day.exercises.first.defId;
        final db = await AppDatabase.instance.database;
        final today = DateTime.now();

        final active = await repository.beginWorkout(day);
        await repository.logWorkoutSets(active, defId, [set]);
        expect((await repository.sessions(defId)).single.sets.length, 1);

        await db.update(
          'workouts',
          {'ended_at': 1},
          where: 'id = ?',
          whereArgs: [active.id],
        );
        expect(await repository.sessions(defId), isEmpty);
        expect(await repository.loggedOn(today), isEmpty);
        expect(await repository.volumeOn(today), isEmpty);
        expect(await repository.averageDailyVolume(), isEmpty);
        expect((await repository.days()).first.exercises.first.current, isNull);

        await repository.saveWorkout(active.id);
        expect((await repository.sessions(defId)).single.sets.length, 1);
        expect(await repository.loggedOn(today), {defId: 1});
        expect(await repository.volumeOn(today), {ExerciseKind.weighted: 500});
      },
    );

    test('editing a session keeps it in its workout', () async {
      final day = await plan(['Bench']);
      final defId = day.exercises.first.defId;
      final workout = await repository.beginWorkout(day);
      await repository.logWorkoutSets(workout, defId, [set, set]);
      await repository.saveWorkout(workout.id);
      await repository.updateSession(defId, DateTime.now(), [
        const SetLog(kg: 55, amount: 8),
      ]);
      final session = (await repository.sessions(defId)).single;
      expect(session.sets.single.kg, 55);
      expect(
        await repository.sessionWorkout(defId, DateTime.now()),
        workout.id,
      );
    });

    test('legacy sets without a workout still count', () async {
      final day = await plan(['Bench']);
      final defId = day.exercises.first.defId;
      await repository.logSession(defId, [set]);
      expect((await repository.sessions(defId)).single.sets.length, 1);
    });

    test(
      'the active workout can be excluded for last-session prefill',
      () async {
        final day = await plan(['Bench']);
        final defId = day.exercises.first.defId;
        await repository.logSession(defId, [set], day: DateTime(2026, 1, 1));
        final active = await repository.beginWorkout(day);
        await repository.logWorkoutSets(active, defId, [
          const SetLog(kg: 70, amount: 5),
        ]);
        final previous = await repository.sessions(
          defId,
          excludeWorkout: active.id,
        );
        expect(previous.single.sets.single.kg, 50);
      },
    );
  });

  group('workout page', () {
    Future<void> open(WidgetTester tester, ProgramDay day) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => WorkoutPage(day: day)),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await settle(tester);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    }

    testWidgets('a fresh start numbers the full list', (tester) async {
      final day = (await real(tester, () => plan(['Bench', 'Row', 'Fly'])));
      await open(tester, day);
      expect(find.text('Exercise 1 of 3'), findsOneWidget);
      await close(tester);
    });

    testWidgets('resuming keeps counting the full list', (tester) async {
      final day = await real(tester, () => plan(['Bench', 'Row', 'Fly']));
      await real(tester, () async {
        final workout = await repository.beginWorkout(day);
        await repository.logWorkoutSets(workout, day.exercises.first.defId, [
          set,
          set,
        ]);
      });
      await open(tester, day);
      expect(find.text('Exercise 2 of 3'), findsOneWidget);
      expect(find.text('Row'), findsOneWidget);
      expect(find.text('Set 1 of 2'), findsOneWidget);
      await close(tester);
    });

    testWidgets('finishing shows a summary and Save keeps the sets', (
      tester,
    ) async {
      final day = await real(tester, () => plan(['Bench']));
      await open(tester, day);
      enterWeight(tester, find.byType(TextField).at(0), '60');
      await tester.enterText(find.byType(TextField).at(1), '10');
      await tester.tap(find.text('Done set'));
      await settle(tester);
      await tester.tap(find.text('Skip rest'));
      await settle(tester);
      await tester.tap(find.text('Finish workout'));
      await settle(tester);

      expect(find.text('Workout complete'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);
      expect(find.text('No comparable history yet'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Total volume'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Total volume'), findsOneWidget);
      expect(find.textContaining('600 kg'), findsWidgets);

      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(find.text('open'), findsOneWidget);
      final sessions = await real(
        tester,
        () => repository.sessions(day.exercises.first.defId),
      );
      expect(sessions.single.sets.single.kg, 60);
      expect(await real(tester, repository.activeWorkout), isNull);
    });

    testWidgets('Discard deletes the workout and its sets', (tester) async {
      final day = await real(tester, () => plan(['Bench']));
      await open(tester, day);
      enterWeight(tester, find.byType(TextField).at(0), '60');
      await tester.enterText(find.byType(TextField).at(1), '10');
      await tester.tap(find.text('Done set'));
      await settle(tester);
      await tester.tap(find.text('Skip rest'));
      await settle(tester);
      await tester.tap(find.text('Finish workout'));
      await settle(tester);

      await tester.tap(find.text('Discard'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await settle(tester);

      expect(find.text('open'), findsOneWidget);
      final defId = day.exercises.first.defId;
      expect(await real(tester, () => repository.sessions(defId)), isEmpty);
      final db = await real(tester, () => AppDatabase.instance.database);
      expect(await real(tester, () => db.query('workouts')), isEmpty);
    });

    testWidgets('leaving mid-workout keeps it resumable', (tester) async {
      final day = await real(tester, () => plan(['Bench']));
      await open(tester, day);
      enterWeight(tester, find.byType(TextField).at(0), '60');
      await tester.enterText(find.byType(TextField).at(1), '10');
      await tester.tap(find.text('Done set'));
      await settle(tester);

      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      final active = await real(tester, repository.activeWorkout);
      expect(active, isNotNull);
      expect(
        (await real(tester, () => repository.workoutSets(active!.id))).length,
        1,
      );
    });

    testWidgets('opening and leaving without a set leaves nothing', (
      tester,
    ) async {
      final day = await real(tester, () => plan(['Bench']));
      await open(tester, day);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      expect(await real(tester, repository.activeWorkout), isNull);
    });
  });

  group('hold button', () {
    testWidgets('a tap steps once and a hold keeps stepping', (tester) async {
      var steps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: HoldButton(
                icon: Icons.add,
                tooltip: 'More',
                onStep: () => steps++,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.add));
      await tester.pump(const Duration(milliseconds: 600));
      expect(steps, 1);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.add)),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final early = steps;
      expect(early, greaterThan(1));
      await tester.pump(const Duration(milliseconds: 1500));
      expect(steps, greaterThan(early + 3));

      await gesture.up();
      await tester.pump();
      final released = steps;
      await tester.pump(const Duration(seconds: 1));
      expect(steps, released);
    });
  });
}
