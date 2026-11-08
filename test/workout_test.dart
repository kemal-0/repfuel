import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/rest_timer.dart';
import 'package:custom_tracker/features/training/workout_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

  group('rest duration', () {
    test('uses the top of the rest range', () {
      expect(restSeconds(const TargetRange(60, 90)), 90);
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

    test('adjust moves the end and reschedules', () {
      var now = start;
      final scheduled = <DateTime>[];
      var cancelled = 0;
      final timer = RestTimer(
        clock: () => now,
        onSchedule: scheduled.add,
        onCancel: () => cancelled++,
      )..start(60);
      now = start.add(const Duration(seconds: 20));
      expect(timer.remaining, 40);

      timer.adjust(15);
      expect(timer.remaining, 55);
      expect(scheduled.last, start.add(const Duration(seconds: 75)));

      timer.skip();
      expect(timer.running, isFalse);
      expect(cancelled, 1);
    });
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

    testWidgets('finishing logs only ticked sets', (tester) async {
      final seededDay = (await tester.runAsync(repository.days))!.first;
      await tester.runAsync(
        () => repository.saveDay(
          dayId: seededDay.id,
          name: 'Push',
          slots: [
            SlotDraft(
              dayId: seededDay.id,
              name: 'Bench',
              kind: ExerciseKind.weighted,
              sets: 3,
              target: const TargetRange(8, 12),
              rest: const TargetRange(60, 90),
            ),
            SlotDraft(
              dayId: seededDay.id,
              name: 'Dip',
              kind: ExerciseKind.bodyweight,
              sets: 2,
              target: const TargetRange(8, 12),
            ),
          ],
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

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '60');
      await tester.enterText(fields.at(1), '10');
      await tester.enterText(fields.at(2), '62,5');
      await tester.enterText(fields.at(3), '8');
      await tester.tap(find.byIcon(Icons.check_circle_outline).first);
      await tester.pump();
      expect(find.textContaining('Rest 1:30'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Finish workout'));
      await settle(tester);

      final bench = await tester.runAsync(
        () => repository.sessions(day.exercises[0].defId),
      );
      final dip = await tester.runAsync(
        () => repository.sessions(day.exercises[1].defId),
      );
      expect(bench!.single.sets.length, 1);
      expect(bench.single.sets.single.kg, 60);
      expect(bench.single.sets.single.amount, 10);
      expect(dip, isEmpty);
    });
  });
}
