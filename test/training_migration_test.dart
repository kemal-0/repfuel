import 'package:custom_tracker/features/training/data/training_types.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/legacy_training.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Row exercise(int id, String name, int dayId) => {
    'id': id,
    'day_id': dayId,
    'name': name,
    'sets': 3,
    'reps': 8,
    'position': 0,
  };

  test('same exercise on two days shares one definition', () {
    final result = convertLegacyTraining([
      exercise(1, 'Bench Press', 1),
      exercise(2, ' bench  press', 4),
    ], []);
    expect(result.defs.length, 1);
    expect(result.slots.map((slot) => slot['def_id']).toSet(), {1});
    expect(result.slots.first['target_max'], 8);
  });

  test('keeps the latest log when two slots share a day', () {
    final result = convertLegacyTraining(
      [exercise(1, 'Squat', 1), exercise(2, 'squat', 2)],
      [
        {
          'id': 1,
          'exercise_id': 1,
          'kg': 100.0,
          'day': '2026-01-01',
          'logged_at': 1,
        },
        {
          'id': 2,
          'exercise_id': 2,
          'kg': 105.0,
          'day': '2026-01-01',
          'logged_at': 2,
        },
      ],
    );
    expect(result.logs.length, 1);
    expect(result.logs.first['kg'], 105.0);
    expect(result.logs.first['amount'], isNull);
  });

  test('migrates a version 5 database', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        singleInstance: false,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      ),
    );
    await db.execute(
      "CREATE TABLE program_days (id INTEGER PRIMARY KEY, weekday INTEGER, name TEXT DEFAULT '')",
    );
    await db.execute('''
      CREATE TABLE exercises (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        day_id INTEGER NOT NULL REFERENCES program_days(id) ON DELETE CASCADE,
        name TEXT NOT NULL, sets INTEGER, reps INTEGER, position INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE lift_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        exercise_id INTEGER NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
        kg REAL NOT NULL, day TEXT NOT NULL, logged_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_lift_logs_exercise ON lift_logs(exercise_id, day)',
    );
    await db.insert('program_days', {'id': 1, 'weekday': 1});
    await db.insert('program_days', {'id': 2, 'weekday': 4});
    await db.insert('exercises', exercise(1, 'Bench', 1));
    await db.insert('exercises', exercise(2, 'BENCH', 2));
    await db.insert('lift_logs', {
      'exercise_id': 1,
      'kg': 60.0,
      'day': '2026-01-01',
      'logged_at': 1,
    });
    await db.insert('lift_logs', {
      'exercise_id': 2,
      'kg': 62.5,
      'day': '2026-01-04',
      'logged_at': 2,
    });

    await db.transaction(AppDatabase.migrateExerciseCatalog);

    expect((await db.query('exercise_defs')).length, 1);
    final slots = await db.query('exercises');
    expect(slots.length, 2);
    expect(slots.map((slot) => slot['def_id']).toSet(), {1});
    expect((await db.query('set_logs')).length, 2);
    await db.close();
  });

  group('target range', () {
    test('parses single values and ranges', () {
      expect(TargetRange.parse('8')!.label, '8');
      expect(TargetRange.parse('8-12')!.label, '8–12');
      expect(TargetRange.parse('8 – 12')!.max, 12);
    });

    test('parses clock times', () {
      final rest = TargetRange.parse('1:30-2:00')!;
      expect(rest.min, 90);
      expect(rest.max, 120);
      expect(rest.clockLabel, '1:30–2:00');
    });

    test('rejects bad input', () {
      for (final text in ['', 'abc', '12-8', '0', '1:75', '1-2-3']) {
        expect(TargetRange.parse(text), isNull, reason: text);
      }
    });
  });

  group('session volume', () {
    final session = SessionLog(
      day: DateTime(2026),
      sets: const [
        SetLog(kg: 60, amount: 10),
        SetLog(kg: 60, amount: 8),
        SetLog(kg: 62.5),
      ],
    );

    test('weighted volume skips sets without reps', () {
      expect(session.volume(ExerciseKind.weighted), 1080);
    });

    test('bodyweight volume ignores weight', () {
      final pushUps = SessionLog(
        day: DateTime(2026),
        sets: const [SetLog(amount: 20), SetLog(amount: 15)],
      );
      expect(pushUps.volume(ExerciseKind.bodyweight), 35);
    });

    test('formats each kind in its own unit', () {
      expect(formatVolume(ExerciseKind.weighted, 12400), '12,400 kg');
      expect(formatVolume(ExerciseKind.isometric, 95), '1 min 35 s');
      expect(formatVolume(ExerciseKind.distance, 2400), '2.40 km');
    });
  });
}
