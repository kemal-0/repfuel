import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/day_edit_page.dart';
import 'package:custom_tracker/features/training/exercise_history_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
    await db.delete('exercises');
    await db.delete('set_logs');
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

  Future<ProgramDay> firstDay(WidgetTester tester, [int index = 0]) async =>
      (await real(tester, repository.days))[index];

  Future<void> openDay(WidgetTester tester, ProgramDay day) async {
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DayEditPage(day: day),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  Future<void> addExercise(
    WidgetTester tester,
    String name, {
    bool existing = false,
    String? kind,
    String target = '8-12',
    String? rest,
  }) async {
    await tester.tap(find.byType(FloatingActionButton));
    await settle(tester);
    await tester.tap(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(InputDecorator),
          )
          .first,
    );
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, name);
    await settle(tester);
    await tester.tap(
      existing ? find.text(name).last : find.text('Create "$name"'),
    );
    await settle(tester);
    if (kind != null) {
      await tester.tap(find.byType(DropdownButtonFormField<ExerciseKind>));
      await settle(tester);
      await tester.tap(find.text(kind).last);
      await settle(tester);
    }
    await tester.enterText(
      find.widgetWithText(TextField, 'Sets').first,
      '3',
    );
    final amount = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(amount.at(1), target);
    if (rest != null) await tester.enterText(amount.at(2), rest);
    await tester.tap(find.text('Done'));
    await settle(tester);
  }

  Future<void> saveDraft(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).first, 'Push');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);
  }

  testWidgets('new exercise stays a draft until saved', (tester) async {
    final day = await firstDay(tester);
    await openDay(tester, day);
    expect(find.text('No exercises yet'), findsOneWidget);
    expect(find.text('Unsaved changes'), findsNothing);

    await addExercise(tester, 'Bench Press', rest: '60-90');

    expect(find.text('Bench Press'), findsOneWidget);
    expect(find.text('Unsaved changes'), findsOneWidget);
    expect(await real(tester, repository.exerciseCount), 0);

    await saveDraft(tester);

    expect(find.text('Day saved'), findsOneWidget);
    expect(find.text('Unsaved changes'), findsNothing);
    final saved = (await firstDay(tester)).exercises.single;
    expect(saved.name, 'Bench Press');
    expect(saved.target.max, 12);
    expect(saved.rest!.max, 90);
  });

  testWidgets('leaving with changes offers discard', (tester) async {
    final day = await firstDay(tester);
    await openDay(tester, day);
    await tester.enterText(find.byType(TextField).first, 'Push');
    await settle(tester);

    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Discard').last);
    await settle(tester);

    expect(find.text('open'), findsOneWidget);
    expect((await firstDay(tester)).name, '');
  });

  testWidgets('leaving unchanged does not prompt', (tester) async {
    final day = await firstDay(tester);
    await openDay(tester, day);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('invalid rest is rejected', (tester) async {
    final day = await firstDay(tester);
    await openDay(tester, day);
    await addExercise(tester, 'Row', rest: 'abc');
    expect(find.textContaining('Use seconds like'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('same exercise on another day shares its id', (tester) async {
    final monday = await firstDay(tester);
    await openDay(tester, monday);
    await addExercise(tester, 'Squat');
    await saveDraft(tester);

    final tuesday = await firstDay(tester, 1);
    await openDay(tester, tuesday);
    await addExercise(tester, 'Squat', existing: true);
    await saveDraft(tester);

    final days = await real(tester, repository.days);
    expect(days[0].exercises.single.defId, days[1].exercises.single.defId);
    expect((await real(tester, repository.catalog)).length, 1);
  });

  testWidgets('moving an exercise applies on save', (tester) async {
    final monday = await firstDay(tester);
    await openDay(tester, monday);
    await addExercise(tester, 'Dip', kind: 'Bodyweight');
    await saveDraft(tester);

    await tester.tap(find.byIcon(Icons.swap_horiz));
    await settle(tester);
    await tester.tap(find.text('Tuesday'));
    await settle(tester);
    expect(find.text('Unsaved changes'), findsOneWidget);
    expect((await firstDay(tester)).exercises.length, 1);

    await saveDraft(tester);
    final days = await real(tester, repository.days);
    expect(days[0].exercises, isEmpty);
    expect(days[1].exercises.single.name, 'Dip');
    expect(days[1].exercises.single.kind, ExerciseKind.bodyweight);
  });

  Future<Exercise> seeded(
    WidgetTester tester,
    String name,
    ExerciseKind kind,
  ) async {
    final day = await firstDay(tester);
    await real(
      tester,
      () => repository.saveDay(
        dayId: day.id,
        name: 'Day',
        slots: [
          SlotDraft(
            dayId: day.id,
            name: name,
            kind: kind,
            sets: 2,
            target: const TargetRange(8, 12),
          ),
        ],
      ),
    );
    return (await firstDay(tester)).exercises.single;
  }

  Future<void> openHistory(WidgetTester tester, Exercise exercise) async {
    await tester.pumpWidget(
      MaterialApp(home: ExerciseHistoryPage(exercise: exercise)),
    );
    await settle(tester);
    await tester.tap(find.text('Log'));
    await settle(tester);
  }

  testWidgets('weighted exercise logs every set', (tester) async {
    final exercise = await seeded(tester, 'Bench', ExerciseKind.weighted);
    await openHistory(tester, exercise);

    expect(find.text('Weight'), findsNWidgets(2));
    expect(find.text('Reps'), findsNWidgets(2));

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '60');
    await tester.enterText(fields.at(1), '10');
    await tester.enterText(fields.at(2), '62,5');
    await tester.enterText(fields.at(3), '8');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);

    expect(find.textContaining('60 kg × 10'), findsOneWidget);
    expect(find.textContaining('1,100 kg'), findsOneWidget);
    final sessions = await real(
      tester,
      () => repository.sessions(exercise.defId),
    );
    expect(sessions.single.sets[1].kg, 62.5);
  });

  testWidgets('bodyweight exercise has no weight field', (tester) async {
    final exercise = await seeded(tester, 'Push-up', ExerciseKind.bodyweight);
    await openHistory(tester, exercise);
    expect(find.text('Weight'), findsNothing);
    expect(find.text('Reps'), findsNWidgets(2));
  });

  testWidgets('isometric exercise asks for seconds', (tester) async {
    final exercise = await seeded(tester, 'Plank', ExerciseKind.isometric);
    await openHistory(tester, exercise);
    expect(find.text('Weight'), findsNothing);
    expect(find.text('Seconds'), findsNWidgets(2));
  });

  testWidgets('volume off logs one value', (tester) async {
    SharedPreferences.setMockInitialValues({'volume_tracking': false});
    final exercise = await seeded(tester, 'Bench', ExerciseKind.weighted);
    await openHistory(tester, exercise);
    expect(find.text('Weight'), findsOneWidget);
    expect(find.text('Reps'), findsNothing);
    expect(find.text('Add set'), findsNothing);
  });

  testWidgets('clear split keeps history', (tester) async {
    final exercise = await seeded(tester, 'Bench', ExerciseKind.weighted);
    await real(
      tester,
      () => repository.logSession(exercise.defId, const [
        SetLog(kg: 60, amount: 10),
      ]),
    );
    await real(tester, () => repository.clearSplit(resetDayNames: true));
    expect(await real(tester, repository.exerciseCount), 0);
    expect(
      (await real(tester, () => repository.sessions(exercise.defId))).length,
      1,
    );
  });

  testWidgets('logged exercise keeps its type', (tester) async {
    final exercise = await seeded(tester, 'Bench', ExerciseKind.weighted);
    await real(
      tester,
      () => repository.logSession(exercise.defId, const [
        SetLog(kg: 60, amount: 10),
      ]),
    );
    final draft = SlotDraft.of(exercise)..kind = ExerciseKind.bodyweight;
    await real(
      tester,
      () => repository.saveDay(
        dayId: exercise.dayId,
        name: 'Day',
        slots: [draft],
      ),
    );
    expect(
      (await real(tester, repository.catalog)).single.kind,
      ExerciseKind.weighted,
    );
  });
}
