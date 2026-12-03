import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/data/weight_steps.dart';
import 'package:custom_tracker/features/training/rest_timer.dart';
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

  SessionLog session(List<SetLog> sets) =>
      SessionLog(day: DateTime(2026, 1, 1), sets: sets);

  group('shouldAddWeight', () {
    const target = TargetRange(8, 12);

    test('true when every set reached the top', () {
      final last = session(const [
        SetLog(kg: 60, amount: 12),
        SetLog(kg: 60, amount: 13),
      ]);
      expect(shouldAddWeight(ExerciseKind.weighted, target, last), isTrue);
    });

    test('false when one set fell short', () {
      final last = session(const [
        SetLog(kg: 60, amount: 12),
        SetLog(kg: 60, amount: 10),
      ]);
      expect(shouldAddWeight(ExerciseKind.weighted, target, last), isFalse);
    });

    test('false without history or reps', () {
      expect(shouldAddWeight(ExerciseKind.weighted, target, null), isFalse);
      expect(
        shouldAddWeight(
          ExerciseKind.weighted,
          target,
          session(const [SetLog(kg: 60)]),
        ),
        isFalse,
      );
    });

    test('false for unweighted kinds', () {
      final last = session(const [SetLog(amount: 15)]);
      expect(shouldAddWeight(ExerciseKind.bodyweight, target, last), isFalse);
    });
  });

  group('suggestedWeight', () {
    const target = TargetRange(8, 12);
    final topped = session(const [
      SetLog(kg: 60, amount: 12),
      SetLog(kg: 60, amount: 12),
    ]);

    test('adds the exercise step to the top weight', () {
      expect(suggestedWeight(ExerciseKind.weighted, target, topped, 5), 65);
    });

    test('falls back to the default step', () {
      expect(
        suggestedWeight(ExerciseKind.weighted, target, topped, null),
        60 + defaultWeightStep,
      );
    });

    test('nothing when a set fell short', () {
      final short = session(const [SetLog(kg: 60, amount: 9)]);
      expect(suggestedWeight(ExerciseKind.weighted, target, short, 5), isNull);
    });
  });

  group('parseWeightSteps', () {
    test('keeps known ids with sensible steps', () {
      const raw =
          '{"steps":[{"id":1,"kg":5},{"id":2,"kg":0.1},{"id":3,"kg":2.5},'
          '{"id":9,"kg":2}]}';
      expect(parseWeightSteps(raw, [1, 2, 3]), {1: 5.0, 3: 2.5});
    });
  });

  group('rest duration', () {
    test('uses the bottom of the rest range', () {
      expect(restSeconds(const TargetRange(60, 90)), 60);
      expect(restSeconds(const TargetRange(120, 120)), 120);
    });

    test('falls back to 90 seconds', () {
      expect(restSeconds(null), 90);
    });
  });

  group('rest timer', () {
    final start = DateTime(2026, 1, 1, 12);

    test('remaining follows the end time', () {
      final end = start.add(const Duration(seconds: 90));
      expect(restRemaining(end, start), 90);
      expect(restRemaining(end, start.add(const Duration(seconds: 30))), 60);
      expect(
        restRemaining(end, start.add(const Duration(milliseconds: 30500))),
        60,
      );
      expect(restRemaining(end, start.add(const Duration(minutes: 5))), 0);
    });

    test('starts at the given length and tracks time rested', () {
      var now = start;
      final scheduled = <DateTime>[];
      var cancelled = 0;
      final timer = RestTimer(
        clock: () => now,
        onSchedule: scheduled.add,
        onCancel: () => cancelled++,
      )..start(60);
      expect(timer.remaining, 60);
      expect(scheduled.single, start.add(const Duration(seconds: 60)));
      now = start.add(const Duration(seconds: 20));
      expect(timer.remaining, 40);

      timer.skip();
      expect(timer.running, isFalse);
      expect(cancelled, 1);
      expect(timer.totalRested, 20);

      now = start.add(const Duration(minutes: 5));
      timer.start(30);
      now = now.add(const Duration(minutes: 2));
      timer.finishIfDue();
      expect(timer.running, isFalse);
      expect(timer.totalRested, 50);
    });
  });

  test('a set needs every value its kind uses', () {
    expect(parseSet(ExerciseKind.weighted, '', '10'), isNull);
    expect(parseSet(ExerciseKind.weighted, '60', ''), isNull);
    expect(parseSet(ExerciseKind.weighted, '62,5', '8')!.amount, 8);
    expect(parseSet(ExerciseKind.bodyweight, '', '12')!.kg, isNull);
  });

  group('workout page', () {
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
      await db.delete('exercises');
      await db.delete('set_logs');
      await db.delete('workouts');
      await db.delete('exercise_defs');
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    SlotDraft bench(int dayId) => SlotDraft(
      dayId: dayId,
      name: 'Bench',
      kind: ExerciseKind.weighted,
      sets: 3,
      target: const TargetRange(8, 12),
      rest: const TargetRange(60, 90),
    );

    SlotDraft dip(int dayId) => SlotDraft(
      dayId: dayId,
      name: 'Dip',
      kind: ExerciseKind.bodyweight,
      sets: 2,
      target: const TargetRange(8, 12),
    );

    test('a day with no exercises is a rest day', () async {
      final seeded = (await repository.days()).first;
      await repository.saveDay(dayId: seeded.id, name: 'Push', slots: []);
      final day = (await repository.days()).first;
      expect(day.isRest, isTrue);
      expect(day.displayName, 'Push');
      expect(day.name, 'Push');
    });

    test('a rest day shows Rest when its name is empty', () async {
      final seeded = (await repository.days()).first;
      await repository.saveDay(dayId: seeded.id, name: 'Off', slots: []);
      expect((await repository.days()).first.displayName, 'Off');
      await repository.saveDay(dayId: seeded.id, name: '  ', slots: []);
      var day = (await repository.days()).first;
      expect(day.isRest, isTrue);
      expect(day.displayName, 'Rest');
      await repository.saveDay(dayId: seeded.id, name: 'rest day', slots: []);
      day = (await repository.days()).first;
      expect(day.name, '');
      expect(day.displayName, 'Rest');
    });

    test('rest is reserved on a day with exercises', () async {
      final seeded = (await repository.days()).first;
      await repository.saveDay(
        dayId: seeded.id,
        name: 'REST',
        slots: [bench(seeded.id)],
      );
      final day = (await repository.days()).first;
      expect(day.isRest, isFalse);
      expect(day.displayName, day.label);
    });

    test('only fully logged exercises drop out', () async {
      final seeded = (await repository.days()).first;
      await repository.saveDay(
        dayId: seeded.id,
        name: 'Push',
        slots: [bench(seeded.id), dip(seeded.id)],
      );
      final day = (await repository.days()).first;
      final defId = day.exercises.first.defId;
      await repository.logSession(defId, const [SetLog(kg: 60, amount: 10)]);
      var logged = await repository.loggedOn(DateTime.now());
      expect(remainingExercises(day, logged).length, 2);
      await repository.logSession(defId, const [
        SetLog(kg: 60, amount: 10),
        SetLog(kg: 60, amount: 10),
        SetLog(kg: 60, amount: 10),
      ]);
      logged = await repository.loggedOn(DateTime.now());
      expect(remainingExercises(day, logged).single.name, 'Dip');
    });

    test('logging again can add instead of replace', () async {
      final seeded = (await repository.days()).first;
      await repository.saveDay(
        dayId: seeded.id,
        name: 'Push',
        slots: [bench(seeded.id)],
      );
      final defId = (await repository.days()).first.exercises.first.defId;
      await repository.logSession(defId, const [SetLog(kg: 60, amount: 10)]);
      await repository.logSession(defId, const [
        SetLog(kg: 50, amount: 12),
      ], append: true);
      expect((await repository.sessions(defId)).single.sets.length, 2);
    });

    testWidgets('runs set by set and saves what was done', (tester) async {
      final seeded = (await tester.runAsync(repository.days))!.first;
      await tester.runAsync(
        () => repository.saveDay(
          dayId: seeded.id,
          name: 'Push',
          slots: [bench(seeded.id), dip(seeded.id)],
        ),
      );
      final day = (await tester.runAsync(repository.days))!.first;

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

      expect(find.text('Set 1 of 3'), findsOneWidget);
      await tester.tap(find.text('Done set'));
      await tester.pump();
      expect(find.textContaining('Enter the weight'), findsOneWidget);

      final fields = find.byType(TextField);
      enterWeight(tester, fields.at(0), '60');
      await tester.enterText(fields.at(1), '10');
      await tester.tap(find.text('Done set'));
      await settle(tester);
      expect(find.text('Rest'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^(1:00|0:5[0-9])$')), findsOneWidget);

      await tester.tap(find.text('Skip rest'));
      await settle(tester);
      expect(find.text('Set 2 of 3'), findsOneWidget);
      expect(find.text('60'), findsOneWidget);

      await tester.tap(find.text('Skip exercise'));
      await settle(tester);
      expect(find.text('Dip'), findsOneWidget);

      await tester.tap(find.text('Skip exercise'));
      await settle(tester);
      expect(find.text('Workout complete'), findsOneWidget);

      final sets = await tester.runAsync(
        () => repository.sessions(day.exercises[0].defId),
      );
      final dips = await tester.runAsync(
        () => repository.sessions(day.exercises[1].defId),
      );
      expect(sets!.single.sets.single.kg, 60);
      expect(dips, isEmpty);
    });
  });
}
