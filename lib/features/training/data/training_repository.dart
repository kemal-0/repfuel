import 'package:custom_tracker/features/training/data/training_types.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/name_key.dart';
import 'package:sqflite/sqflite.dart';

export 'package:custom_tracker/features/training/data/training_types.dart';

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

class ExerciseDef {
  const ExerciseDef({
    required this.id,
    required this.name,
    required this.kind,
    required this.logCount,
  });

  final int id;
  final String name;
  final ExerciseKind kind;
  final int logCount;
}

class Exercise {
  const Exercise({
    required this.id,
    required this.defId,
    required this.dayId,
    required this.name,
    required this.kind,
    required this.sets,
    required this.target,
    required this.rest,
    required this.position,
    this.currentKg,
    this.currentAmount,
    this.lastChanged,
  });

  final int id;
  final int defId;
  final int dayId;
  final String name;
  final ExerciseKind kind;
  final int sets;
  final TargetRange target;
  final TargetRange? rest;
  final int position;
  final double? currentKg;
  final double? currentAmount;
  final DateTime? lastChanged;

  String get scheme => '$sets x ${target.label}${kind.targetSuffix}';

  double? get current => kind.usesWeight ? currentKg : currentAmount;
}

class SlotDraft {
  SlotDraft({
    this.id,
    this.defId,
    required this.dayId,
    required this.name,
    required this.kind,
    required this.sets,
    required this.target,
    this.rest,
  });

  factory SlotDraft.of(Exercise exercise) => SlotDraft(
    id: exercise.id,
    defId: exercise.defId,
    dayId: exercise.dayId,
    name: exercise.name,
    kind: exercise.kind,
    sets: exercise.sets,
    target: exercise.target,
    rest: exercise.rest,
  );

  final int? id;
  int? defId;
  int dayId;
  String name;
  ExerciseKind kind;
  int sets;
  TargetRange target;
  TargetRange? rest;

  String get scheme => '$sets x ${target.label}${kind.targetSuffix}';

  String get signature =>
      '$id|$defId|$dayId|$name|${kind.name}|$sets|${target.min}|${target.max}|'
      '${rest?.min}|${rest?.max}';
}

bool isReservedDayName(String name) =>
    const {'rest', 'rest day'}.contains(name.trim().toLowerCase());

int plannedSets(ProgramDay day, int defId) => day.exercises
    .where((exercise) => exercise.defId == defId)
    .fold(0, (sum, exercise) => sum + (exercise.sets < 1 ? 1 : exercise.sets));

List<Exercise> remainingExercises(ProgramDay day, Map<int, int> logged) {
  final seen = <int>{};
  return [
    for (final exercise in day.exercises)
      if (seen.add(exercise.defId) &&
          (logged[exercise.defId] ?? 0) < plannedSets(day, exercise.defId))
        exercise,
  ];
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

  bool get isRest => exercises.isEmpty;
  String get label => weekdayNames[weekday - 1];
  String get displayName => isRest
      ? 'Rest'
      : name.trim().isEmpty
      ? label
      : name.trim();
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
      SELECT e.*, d.name AS name, d.kind AS kind, latest.day AS last_day,
             (SELECT MAX(s.kg) FROM set_logs s
              WHERE s.def_id = e.def_id AND s.day = latest.day) AS current_kg,
             (SELECT MAX(s.amount) FROM set_logs s
              WHERE s.def_id = e.def_id AND s.day = latest.day) AS current_amount
      FROM exercises e
      JOIN exercise_defs d ON d.id = e.def_id
      LEFT JOIN (
        SELECT def_id, MAX(day) AS day FROM set_logs GROUP BY def_id
      ) latest ON latest.def_id = e.def_id
      ORDER BY e.position ASC, e.id ASC
    ''');

    final byDay = <int, List<Exercise>>{};
    for (final row in exerciseRows) {
      final dayId = row['day_id'] as int;
      final lastDay = row['last_day'] as String?;
      final restMin = row['rest_min'] as int?;
      final restMax = row['rest_max'] as int?;
      byDay.putIfAbsent(dayId, () => []).add(
        Exercise(
          id: row['id'] as int,
          defId: row['def_id'] as int,
          dayId: dayId,
          name: row['name'] as String,
          kind: ExerciseKind.fromName(row['kind'] as String?),
          sets: row['sets'] as int,
          target: TargetRange(
            row['target_min'] as int,
            row['target_max'] as int,
          ),
          rest: restMin == null || restMax == null
              ? null
              : TargetRange(restMin, restMax),
          position: row['position'] as int,
          currentKg: (row['current_kg'] as num?)?.toDouble(),
          currentAmount: (row['current_amount'] as num?)?.toDouble(),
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

  Future<List<ExerciseDef>> catalog() async {
    final db = await _source.database;
    final rows = await db.rawQuery('''
      SELECT d.id, d.name, d.kind, COUNT(s.amount) AS log_count
      FROM exercise_defs d
      LEFT JOIN set_logs s ON s.def_id = d.id
      GROUP BY d.id
      ORDER BY d.name_key ASC
    ''');
    return rows
        .map(
          (row) => ExerciseDef(
            id: row['id'] as int,
            name: row['name'] as String,
            kind: ExerciseKind.fromName(row['kind'] as String?),
            logCount: row['log_count'] as int,
          ),
        )
        .toList();
  }

  Future<void> saveDay({
    required int dayId,
    required String name,
    required List<SlotDraft> slots,
  }) async {
    final db = await _source.database;
    await db.transaction((txn) async {
      await txn.update(
        'program_days',
        {
          'name':
              slots.every((slot) => slot.dayId != dayId) ||
                  isReservedDayName(name)
              ? ''
              : name.trim(),
        },
        where: 'id = ?',
        whereArgs: [dayId],
      );

      final existing = await txn.query(
        'exercises',
        columns: ['id'],
        where: 'day_id = ?',
        whereArgs: [dayId],
      );
      final kept = slots.map((slot) => slot.id).toSet();
      for (final row in existing) {
        if (!kept.contains(row['id'])) {
          await txn.delete(
            'exercises',
            where: 'id = ?',
            whereArgs: [row['id']],
          );
        }
      }

      var position = 0;
      for (final slot in slots.where((slot) => slot.dayId == dayId)) {
        await _writeSlot(txn, slot, position++);
      }
      for (final slot in slots.where((slot) => slot.dayId != dayId)) {
        final rows = await txn.rawQuery(
          'SELECT COALESCE(MAX(position), -1) + 1 AS next FROM exercises '
          'WHERE day_id = ?',
          [slot.dayId],
        );
        await _writeSlot(txn, slot, (rows.first['next'] as int?) ?? 0);
      }
    });
  }

  Future<void> _writeSlot(Transaction txn, SlotDraft slot, int position) async {
    final defId = await _resolveDef(txn, slot);
    final values = {
      'day_id': slot.dayId,
      'def_id': defId,
      'sets': slot.sets,
      'target_min': slot.target.min,
      'target_max': slot.target.max,
      'rest_min': slot.rest?.min,
      'rest_max': slot.rest?.max,
      'position': position,
    };
    if (slot.id == null) {
      await txn.insert('exercises', values);
    } else {
      await txn.update(
        'exercises',
        values,
        where: 'id = ?',
        whereArgs: [slot.id],
      );
    }
  }

  Future<int> _resolveDef(Transaction txn, SlotDraft slot) async {
    final key = nameKey(slot.name);
    final rows = slot.defId != null
        ? await txn.query(
            'exercise_defs',
            where: 'id = ?',
            whereArgs: [slot.defId],
            limit: 1,
          )
        : await txn.query(
            'exercise_defs',
            where: 'name_key = ?',
            whereArgs: [key],
            limit: 1,
          );
    if (rows.isEmpty) {
      return txn.insert('exercise_defs', {
        'name': slot.name.trim(),
        'name_key': key,
        'kind': slot.kind.name,
      });
    }

    final defId = rows.first['id'] as int;
    if (rows.first['kind'] != slot.kind.name) {
      final logs = await txn.rawQuery(
        'SELECT COUNT(amount) AS n FROM set_logs WHERE def_id = ?',
        [defId],
      );
      if (logs.first['n'] == 0) {
        await txn.update(
          'exercise_defs',
          {'kind': slot.kind.name},
          where: 'id = ?',
          whereArgs: [defId],
        );
      }
    }
    return defId;
  }

  Future<bool> renameDef(int defId, String name) async {
    final db = await _source.database;
    final key = nameKey(name);
    final clash = await db.query(
      'exercise_defs',
      where: 'name_key = ? AND id <> ?',
      whereArgs: [key, defId],
      limit: 1,
    );
    if (clash.isNotEmpty) return false;
    await db.update(
      'exercise_defs',
      {'name': name.trim(), 'name_key': key},
      where: 'id = ?',
      whereArgs: [defId],
    );
    return true;
  }

  Future<void> deleteDef(int defId) async {
    final db = await _source.database;
    await db.delete('exercise_defs', where: 'id = ?', whereArgs: [defId]);
  }

  Future<void> logSession(
    int defId,
    List<SetLog> sets, {
    DateTime? day,
    bool append = false,
  }) async {
    final db = await _source.database;
    final today = dayKey(day ?? DateTime.now());
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      var start = 0;
      if (append) {
        final rows = await txn.rawQuery(
          'SELECT COUNT(*) AS n FROM set_logs WHERE def_id = ? AND day = ?',
          [defId, today],
        );
        start = rows.first['n'] as int;
      } else {
        await txn.delete(
          'set_logs',
          where: 'def_id = ? AND day = ?',
          whereArgs: [defId, today],
        );
      }
      for (var i = 0; i < sets.length; i++) {
        await txn.insert('set_logs', {
          'def_id': defId,
          'day': today,
          'set_index': start + i,
          'kg': sets[i].kg,
          'amount': sets[i].amount,
          'logged_at': now,
        });
      }
    });
  }

  Future<void> deleteSession(int defId, DateTime day) async {
    final db = await _source.database;
    await db.delete(
      'set_logs',
      where: 'def_id = ? AND day = ?',
      whereArgs: [defId, dayKey(day)],
    );
  }

  Future<List<SessionLog>> sessions(int defId, {DateTime? from}) async {
    final db = await _source.database;
    final rows = await db.query(
      'set_logs',
      where: from == null ? 'def_id = ?' : 'def_id = ? AND day >= ?',
      whereArgs: from == null ? [defId] : [defId, dayKey(from)],
      orderBy: 'day ASC, set_index ASC',
    );
    final byDay = <String, List<SetLog>>{};
    for (final row in rows) {
      byDay.putIfAbsent(row['day'] as String, () => []).add(
        SetLog(
          kg: (row['kg'] as num?)?.toDouble(),
          amount: (row['amount'] as num?)?.toDouble(),
        ),
      );
    }
    return [
      for (final entry in byDay.entries)
        SessionLog(day: DateTime.parse(entry.key), sets: entry.value),
    ];
  }

  Future<Map<int, int>> loggedOn(DateTime day) async {
    final db = await _source.database;
    final rows = await db.query(
      'set_logs',
      columns: ['def_id', 'COUNT(*) AS n'],
      where: 'day = ?',
      whereArgs: [dayKey(day)],
      groupBy: 'def_id',
    );
    return {for (final row in rows) row['def_id'] as int: row['n'] as int};
  }

  static const _setVolume = '''
    SUM(CASE WHEN d.kind = 'weighted' THEN s.kg * s.amount
             ELSE s.amount END)
  ''';

  Map<ExerciseKind, double> _volumes(List<Map<String, Object?>> rows) => {
    for (final row in rows)
      if (((row['total'] as num?) ?? 0) > 0)
        ExerciseKind.fromName(row['kind'] as String?):
            (row['total'] as num).toDouble(),
  };

  Future<Map<ExerciseKind, double>> volumeOn(DateTime day) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT d.kind AS kind, $_setVolume AS total
      FROM set_logs s
      JOIN exercise_defs d ON d.id = s.def_id
      WHERE s.amount IS NOT NULL AND s.day = ?
      GROUP BY d.kind
    ''',
      [dayKey(day)],
    );
    return _volumes(rows);
  }

  Future<Map<ExerciseKind, double>> averageDailyVolume() async {
    final db = await _source.database;
    final rows = await db.rawQuery('''
      SELECT d.kind AS kind,
             $_setVolume * 1.0 / COUNT(DISTINCT s.day) AS total
      FROM set_logs s
      JOIN exercise_defs d ON d.id = s.def_id
      WHERE s.amount IS NOT NULL
      GROUP BY d.kind
    ''');
    return _volumes(rows);
  }

  Future<int> exerciseCount() async {
    final db = await _source.database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM exercises');
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<void> clearSplit({required bool resetDayNames}) async {
    final db = await _source.database;
    await db.transaction((txn) async {
      await txn.delete('exercises');
      if (resetDayNames) {
        await txn.update('program_days', {'name': ''});
      }
    });
  }
}
