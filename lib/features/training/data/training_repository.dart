import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_key.dart';

const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

class Program {
  const Program({required this.name, this.endDate});

  final String name;
  final DateTime? endDate;

  int? get daysLeft {
    if (endDate == null) return null;
    final today = dayStart(DateTime.now());
    return dayStart(endDate!).difference(today).inDays;
  }
}

class Exercise {
  const Exercise({
    required this.id,
    required this.dayId,
    required this.name,
    required this.sets,
    required this.reps,
    required this.position,
    this.currentKg,
    this.lastChanged,
  });

  final int id;
  final int dayId;
  final String name;
  final int sets;
  final int reps;
  final int position;
  final double? currentKg;
  final DateTime? lastChanged;

  String get scheme => '$sets x $reps';
}

class ProgramDay {
  const ProgramDay({
    required this.id,
    required this.weekday,
    required this.name,
    required this.exercises,
  });

  final int id;
  final int weekday;
  final String name;
  final List<Exercise> exercises;

  bool get isRest => name.trim().isEmpty;
  String get label => weekdayNames[weekday - 1];
}

class LiftPoint {
  const LiftPoint({required this.id, required this.day, required this.kg});
  final int id;
  final DateTime day;
  final double kg;
}

class TrainingRepository {
  const TrainingRepository(this._source);

  final AppDatabase _source;

  Future<Program> program() async {
    final db = await _source.database;
    final rows = await db.query('program', where: 'id = 1', limit: 1);
    if (rows.isEmpty) return const Program(name: 'My split');
    final row = rows.first;
    final end = row['end_date'] as String?;
    return Program(
      name: row['name'] as String,
      endDate: end == null ? null : DateTime.tryParse(end),
    );
  }

  Future<void> saveProgram(Program program) async {
    final db = await _source.database;
    await db.update(
      'program',
      {
        'name': program.name,
        'end_date': program.endDate == null
            ? null
            : dayKey(program.endDate!),
      },
      where: 'id = 1',
    );
  }

  Future<List<ProgramDay>> days() async {
    final db = await _source.database;
    final dayRows = await db.query('program_days', orderBy: 'weekday ASC');

    final exerciseRows = await db.rawQuery('''
      SELECT e.*,
             (SELECT l.kg FROM lift_logs l
              WHERE l.exercise_id = e.id
              ORDER BY l.day DESC, l.id DESC LIMIT 1) AS current_kg,
             (SELECT l.day FROM lift_logs l
              WHERE l.exercise_id = e.id
              ORDER BY l.day DESC, l.id DESC LIMIT 1) AS last_day
      FROM exercises e
      ORDER BY e.position ASC, e.id ASC
    ''');

    final byDay = <int, List<Exercise>>{};
    for (final row in exerciseRows) {
      final dayId = row['day_id'] as int;
      final lastDay = row['last_day'] as String?;
      byDay.putIfAbsent(dayId, () => []).add(
        Exercise(
          id: row['id'] as int,
          dayId: dayId,
          name: row['name'] as String,
          sets: row['sets'] as int,
          reps: row['reps'] as int,
          position: row['position'] as int,
          currentKg: (row['current_kg'] as num?)?.toDouble(),
          lastChanged: lastDay == null ? null : DateTime.tryParse(lastDay),
        ),
      );
    }

    return dayRows
        .map(
          (row) => ProgramDay(
            id: row['id'] as int,
            weekday: row['weekday'] as int,
            name: row['name'] as String,
            exercises: byDay[row['id'] as int] ?? const [],
          ),
        )
        .toList();
  }

  Future<void> renameDay(int dayId, String name) async {
    final db = await _source.database;
    await db.update(
      'program_days',
      {'name': name.trim()},
      where: 'id = ?',
      whereArgs: [dayId],
    );
  }

  Future<void> addExercise({
    required int dayId,
    required String name,
    required int sets,
    required int reps,
  }) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS next FROM exercises '
      'WHERE day_id = ?',
      [dayId],
    );
    await db.insert('exercises', {
      'day_id': dayId,
      'name': name.trim(),
      'sets': sets,
      'reps': reps,
      'position': (rows.first['next'] as int?) ?? 0,
    });
  }

  Future<void> updateExercise({
    required int id,
    required String name,
    required int sets,
    required int reps,
  }) async {
    final db = await _source.database;
    await db.update(
      'exercises',
      {'name': name.trim(), 'sets': sets, 'reps': reps},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteExercise(int id) async {
    final db = await _source.database;
    await db.delete('exercises', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> reorder(int dayId, List<int> orderedIds) async {
    final db = await _source.database;
    await db.transaction((txn) async {
      for (var i = 0; i < orderedIds.length; i++) {
        await txn.update(
          'exercises',
          {'position': i},
          where: 'id = ? AND day_id = ?',
          whereArgs: [orderedIds[i], dayId],
        );
      }
    });
  }

  Future<void> moveExercise(int exerciseId, int targetDayId) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS next FROM exercises '
      'WHERE day_id = ?',
      [targetDayId],
    );
    await db.update(
      'exercises',
      {'day_id': targetDayId, 'position': (rows.first['next'] as int?) ?? 0},
      where: 'id = ?',
      whereArgs: [exerciseId],
    );
  }

  Future<void> logLift(int exerciseId, double kg) async {
    final db = await _source.database;
    final today = dayKey(DateTime.now());
    await db.delete(
      'lift_logs',
      where: 'exercise_id = ? AND day = ?',
      whereArgs: [exerciseId, today],
    );
    await db.insert('lift_logs', {
      'exercise_id': exerciseId,
      'kg': kg,
      'day': today,
      'logged_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<List<LiftPoint>> history(int exerciseId, {DateTime? from}) async {
    final db = await _source.database;
    final rows = from == null
        ? await db.query(
            'lift_logs',
            where: 'exercise_id = ?',
            whereArgs: [exerciseId],
            orderBy: 'day ASC',
          )
        : await db.query(
            'lift_logs',
            where: 'exercise_id = ? AND day >= ?',
            whereArgs: [exerciseId, dayKey(from)],
            orderBy: 'day ASC',
          );
    return rows
        .map(
          (row) => LiftPoint(
            id: row['id'] as int,
            day: DateTime.parse(row['day'] as String),
            kg: (row['kg'] as num).toDouble(),
          ),
        )
        .toList();
  }

  Future<int> liftCountFor(int exerciseId) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM lift_logs WHERE exercise_id = ?',
      [exerciseId],
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<(int exercises, int logs)> splitStats() async {
    final db = await _source.database;
    final ex = await db.rawQuery('SELECT COUNT(*) AS n FROM exercises');
    final logs = await db.rawQuery('SELECT COUNT(*) AS n FROM lift_logs');
    return (
      (ex.first['n'] as int?) ?? 0,
      (logs.first['n'] as int?) ?? 0,
    );
  }

  Future<void> clearSplit({required bool resetDayNames}) async {
    final db = await _source.database;
    await db.transaction((txn) async {
      await txn.delete('lift_logs');
      await txn.delete('exercises');
      if (resetDayNames) {
        await txn.update('program_days', {'name': ''});
      }
    });
  }

  Future<void> deleteLift(int logId) async {
    final db = await _source.database;
    await db.delete('lift_logs', where: 'id = ?', whereArgs: [logId]);
  }

  Future<List<Exercise>> allExercises() async {
    final all = await days();
    return [for (final day in all) ...day.exercises];
  }
}
