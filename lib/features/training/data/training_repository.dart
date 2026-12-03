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
    this.weightStep,
  });

  final int id;
  final String name;
  final ExerciseKind kind;
  final int logCount;
  final double? weightStep;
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
    this.weightStep,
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
  final double? weightStep;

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

  ProgramDay on(int weekday) =>
      ProgramDay(id: id, weekday: weekday, name: name, exercises: exercises);

  bool get isRest => exercises.isEmpty;
  String get label => weekdayNames[weekday - 1];
  String get displayName => name.trim().isNotEmpty
      ? name.trim()
      : isRest
      ? 'Rest'
      : label;

  String get signature => workoutSignature(exercises.map((e) => e.defId));
}

String workoutSignature(Iterable<int> defIds) =>
    (defIds.toList()..sort()).join(',');

class Workout {
  const Workout({
    required this.id,
    required this.day,
    required this.weekday,
    required this.name,
    required this.signature,
    required this.startedAt,
    required this.endedAt,
    required this.restSeconds,
    required this.saved,
  });

  factory Workout.fromRow(Map<String, Object?> row) => Workout(
    id: row['id'] as int,
    day: row['day'] as String,
    weekday: row['weekday'] as int,
    name: row['name'] as String,
    signature: row['signature'] as String,
    startedAt: DateTime.fromMillisecondsSinceEpoch(row['started_at'] as int),
    endedAt: row['ended_at'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(row['ended_at'] as int),
    restSeconds: row['rest_seconds'] as int,
    saved: row['saved'] == 1,
  );

  final int id;
  final String day;
  final int weekday;
  final String name;
  final String signature;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int restSeconds;
  final bool saved;
}

class PastWorkout {
  const PastWorkout({
    required this.day,
    required this.exercises,
    required this.sets,
    this.workout,
  });

  final DateTime day;
  final int exercises;
  final int sets;
  final Workout? workout;

  String get name => workout?.name ?? 'Logged sets';

  Duration? get duration {
    final ended = workout?.endedAt;
    return ended?.difference(workout!.startedAt);
  }
}

class PastExercise {
  const PastExercise({
    required this.name,
    required this.kind,
    required this.session,
  });

  final String name;
  final ExerciseKind kind;
  final SessionLog session;
}

class DurationHistory {
  const DurationHistory({required this.average, required this.count});

  final Duration average;
  final int count;
}

String _visible([String alias = '']) =>
    '(${alias}workout_id IS NULL OR ${alias}workout_id IN '
    '(SELECT id FROM workouts WHERE saved = 1 OR ended_at IS NULL))';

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
    await db.update('program', {
      'name': program.name,
      'end_date': program.endDate == null ? null : dayKey(program.endDate!),
    }, where: 'id = 1');
  }

  Future<List<ProgramDay>> days() async {
    final db = await _source.database;
    final dayRows = await db.query('program_days', orderBy: 'weekday ASC');

    final exerciseRows = await db.rawQuery('''
      SELECT e.*, d.name AS name, d.kind AS kind, d.weight_step AS weight_step,
             latest.day AS last_day,
             (SELECT MAX(s.kg) FROM set_logs s
              WHERE s.def_id = e.def_id AND s.day = latest.day
                AND ${_visible('s.')}) AS current_kg,
             (SELECT MAX(s.amount) FROM set_logs s
              WHERE s.def_id = e.def_id AND s.day = latest.day
                AND ${_visible('s.')}) AS current_amount
      FROM exercises e
      JOIN exercise_defs d ON d.id = e.def_id
      LEFT JOIN (
        SELECT def_id, MAX(day) AS day FROM set_logs
        WHERE ${_visible()} GROUP BY def_id
      ) latest ON latest.def_id = e.def_id
      ORDER BY e.position ASC, e.id ASC
    ''');

    final byDay = <int, List<Exercise>>{};
    for (final row in exerciseRows) {
      final dayId = row['day_id'] as int;
      final lastDay = row['last_day'] as String?;
      final restMin = row['rest_min'] as int?;
      final restMax = row['rest_max'] as int?;
      byDay
          .putIfAbsent(dayId, () => [])
          .add(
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
              weightStep: (row['weight_step'] as num?)?.toDouble(),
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

  Future<List<ProgramDay>> schedule(DateTime from) async {
    final plan = {for (final day in await days()) day.weekday: day};
    final dates = [
      for (var i = 0; i < 7; i++) DateTime(from.year, from.month, from.day + i),
    ];
    final db = await _source.database;
    final rows = await db.query(
      'day_swaps',
      where: 'day BETWEEN ? AND ?',
      whereArgs: [dayKey(dates.first), dayKey(dates.last)],
    );
    final swaps = {
      for (final row in rows) row['day'] as String: row['weekday'] as int,
    };
    return [
      for (final date in dates)
        ?plan[swaps[dayKey(date)] ?? date.weekday]?.on(date.weekday),
    ];
  }

  Future<void> swapDays(DateTime a, DateTime b) async {
    final db = await _source.database;
    await db.transaction((txn) async {
      Future<int> planned(DateTime day) async {
        final rows = await txn.query(
          'day_swaps',
          where: 'day = ?',
          whereArgs: [dayKey(day)],
        );
        return rows.firstOrNull?['weekday'] as int? ?? day.weekday;
      }

      final first = await planned(a);
      final second = await planned(b);
      for (final (day, weekday) in [(a, second), (b, first)]) {
        await txn.delete(
          'day_swaps',
          where: 'day = ?',
          whereArgs: [dayKey(day)],
        );
        if (weekday == day.weekday) continue;
        await txn.insert('day_swaps', {'day': dayKey(day), 'weekday': weekday});
      }
    });
  }

  Future<void> clearSwaps(DateTime from, DateTime to) async {
    final db = await _source.database;
    await db.delete(
      'day_swaps',
      where: 'day BETWEEN ? AND ?',
      whereArgs: [dayKey(from), dayKey(to)],
    );
  }

  Future<List<PastWorkout>> pastWorkouts() async {
    final db = await _source.database;
    final saved = await db.rawQuery('''
      SELECT w.*, COUNT(s.id) AS sets, COUNT(DISTINCT s.def_id) AS exercises
      FROM workouts w LEFT JOIN set_logs s ON s.workout_id = w.id
      WHERE w.saved = 1
      GROUP BY w.id
      ORDER BY w.started_at DESC
    ''');
    final loose = await db.rawQuery('''
      SELECT day, COUNT(*) AS sets, COUNT(DISTINCT def_id) AS exercises
      FROM set_logs WHERE workout_id IS NULL
      GROUP BY day
    ''');
    final result = [
      for (final row in saved)
        PastWorkout(
          day: DateTime.parse(row['day'] as String),
          exercises: row['exercises'] as int,
          sets: row['sets'] as int,
          workout: Workout.fromRow(row),
        ),
      for (final row in loose)
        PastWorkout(
          day: DateTime.parse(row['day'] as String),
          exercises: row['exercises'] as int,
          sets: row['sets'] as int,
        ),
    ];
    int start(PastWorkout past) =>
        past.workout?.startedAt.millisecondsSinceEpoch ?? 0;
    return result..sort((a, b) {
      final byDay = b.day.compareTo(a.day);
      return byDay != 0 ? byDay : start(b).compareTo(start(a));
    });
  }

  static (String, List<Object?>) _pastSets(PastWorkout past) =>
      past.workout == null
      ? ('workout_id IS NULL AND day = ?', [dayKey(past.day)])
      : ('workout_id = ?', [past.workout!.id]);

  Future<List<PastExercise>> pastExercises(PastWorkout past) async {
    final db = await _source.database;
    final (where, args) = _pastSets(past);
    final rows = await db.rawQuery('''
      SELECT s.def_id, s.kg, s.amount, d.name, d.kind
      FROM set_logs s JOIN exercise_defs d ON d.id = s.def_id
      WHERE $where
      ORDER BY s.logged_at, s.def_id, s.set_index, s.id
    ''', args);
    final grouped = <int, List<Map<String, Object?>>>{};
    for (final row in rows) {
      grouped.putIfAbsent(row['def_id'] as int, () => []).add(row);
    }
    return [
      for (final sets in grouped.values)
        PastExercise(
          name: sets.first['name'] as String,
          kind: ExerciseKind.fromName(sets.first['kind'] as String?),
          session: SessionLog(
            day: past.day,
            sets: [
              for (final row in sets)
                SetLog(
                  kg: (row['kg'] as num?)?.toDouble(),
                  amount: (row['amount'] as num?)?.toDouble(),
                ),
            ],
          ),
        ),
    ];
  }

  Future<void> deletePastWorkout(PastWorkout past) async {
    final workout = past.workout;
    if (workout != null) return discardWorkout(workout.id);
    final db = await _source.database;
    final (where, args) = _pastSets(past);
    await db.delete('set_logs', where: where, whereArgs: args);
  }

  Future<List<ExerciseDef>> catalog() async {
    final db = await _source.database;
    final rows = await db.rawQuery('''
      SELECT d.id, d.name, d.kind, d.weight_step, COUNT(s.amount) AS log_count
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
            weightStep: (row['weight_step'] as num?)?.toDouble(),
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
        {'name': isReservedDayName(name) ? '' : name.trim()},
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

  Future<void> setWeightStep(int defId, double? kg) async {
    final db = await _source.database;
    await db.update(
      'exercise_defs',
      {'weight_step': kg},
      where: 'id = ?',
      whereArgs: [defId],
    );
  }

  Future<List<ExerciseDef>> defsWithoutStep() async {
    final db = await _source.database;
    final rows = await db.rawQuery('''
      SELECT DISTINCT d.id, d.name, d.kind FROM exercise_defs d
      JOIN exercises e ON e.def_id = d.id
      WHERE d.kind = 'weighted' AND d.weight_step IS NULL
    ''');
    return [
      for (final row in rows)
        ExerciseDef(
          id: row['id'] as int,
          name: row['name'] as String,
          kind: ExerciseKind.weighted,
          logCount: 0,
        ),
    ];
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

  Future<Workout?> activeWorkout() async {
    final db = await _source.database;
    final rows = await db.query(
      'workouts',
      where: 'saved = 0 AND ended_at IS NULL',
      orderBy: 'id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : Workout.fromRow(rows.first);
  }

  Future<Workout> beginWorkout(ProgramDay day, {DateTime? now}) async {
    final db = await _source.database;
    final moment = now ?? DateTime.now();
    final today = dayKey(moment);
    return db.transaction((txn) async {
      final open = await txn.query(
        'workouts',
        where: 'saved = 0 AND ended_at IS NULL',
        orderBy: 'id DESC',
      );
      Workout? reuse;
      for (final row in open) {
        final workout = Workout.fromRow(row);
        if (reuse == null && workout.day == today) {
          reuse = workout;
        } else {
          await _closeStale(txn, workout);
        }
      }
      if (reuse != null) return reuse;
      final id = await txn.insert('workouts', {
        'day': today,
        'weekday': day.weekday,
        'name': day.displayName,
        'signature': day.signature,
        'started_at': moment.millisecondsSinceEpoch,
        'rest_seconds': 0,
        'saved': 0,
      });
      final rows = await txn.query(
        'workouts',
        where: 'id = ?',
        whereArgs: [id],
      );
      return Workout.fromRow(rows.first);
    });
  }

  Future<void> _closeStale(Transaction txn, Workout workout) async {
    final rows = await txn.rawQuery(
      'SELECT COUNT(*) AS n, MAX(logged_at) AS last FROM set_logs '
      'WHERE workout_id = ?',
      [workout.id],
    );
    if ((rows.first['n'] as int) == 0) {
      await txn.delete('workouts', where: 'id = ?', whereArgs: [workout.id]);
      return;
    }
    await txn.update(
      'workouts',
      {'saved': 1, 'ended_at': rows.first['last']},
      where: 'id = ?',
      whereArgs: [workout.id],
    );
  }

  Future<void> logWorkoutSets(
    Workout workout,
    int defId,
    List<SetLog> sets,
  ) async {
    final db = await _source.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete(
        'set_logs',
        where: 'workout_id = ? AND def_id = ?',
        whereArgs: [workout.id, defId],
      );
      for (var i = 0; i < sets.length; i++) {
        await txn.insert('set_logs', {
          'def_id': defId,
          'day': workout.day,
          'set_index': i,
          'kg': sets[i].kg,
          'amount': sets[i].amount,
          'logged_at': now,
          'workout_id': workout.id,
        });
      }
    });
  }

  Future<Map<int, List<SetLog>>> workoutSets(int workoutId) async {
    final db = await _source.database;
    final rows = await db.query(
      'set_logs',
      where: 'workout_id = ?',
      whereArgs: [workoutId],
      orderBy: 'set_index ASC, id ASC',
    );
    final result = <int, List<SetLog>>{};
    for (final row in rows) {
      result
          .putIfAbsent(row['def_id'] as int, () => [])
          .add(
            SetLog(
              kg: (row['kg'] as num?)?.toDouble(),
              amount: (row['amount'] as num?)?.toDouble(),
            ),
          );
    }
    return result;
  }

  Future<void> setWorkoutRest(int workoutId, int seconds) async {
    final db = await _source.database;
    await db.update(
      'workouts',
      {'rest_seconds': seconds},
      where: 'id = ?',
      whereArgs: [workoutId],
    );
  }

  Future<void> saveWorkout(int workoutId, {DateTime? now}) async {
    final db = await _source.database;
    await db.update(
      'workouts',
      {'saved': 1, 'ended_at': (now ?? DateTime.now()).millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [workoutId],
    );
  }

  Future<void> discardWorkout(int workoutId) async {
    final db = await _source.database;
    await db.transaction((txn) async {
      await txn.delete(
        'set_logs',
        where: 'workout_id = ?',
        whereArgs: [workoutId],
      );
      await txn.delete('workouts', where: 'id = ?', whereArgs: [workoutId]);
    });
  }

  Future<DateTime?> lastSetAt(int workoutId) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT MAX(logged_at) AS last FROM set_logs WHERE workout_id = ?',
      [workoutId],
    );
    final last = rows.first['last'] as int?;
    return last == null ? null : DateTime.fromMillisecondsSinceEpoch(last);
  }

  Future<bool> workoutHasSets(int workoutId) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM set_logs WHERE workout_id = ?',
      [workoutId],
    );
    return (rows.first['n'] as int) > 0;
  }

  Future<DurationHistory?> durationHistory(
    String signature, {
    int? excluding,
  }) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT AVG(ended_at - started_at) AS avg, COUNT(*) AS n FROM workouts '
      'WHERE saved = 1 AND ended_at IS NOT NULL AND signature = ? AND id <> ?',
      [signature, excluding ?? -1],
    );
    final count = rows.first['n'] as int;
    final average = (rows.first['avg'] as num?)?.toDouble();
    if (count == 0 || average == null) return null;
    return DurationHistory(
      average: Duration(milliseconds: average.round()),
      count: count,
    );
  }

  Future<void> updateSession(
    int defId,
    DateTime day,
    List<SetLog> sets, {
    int? workoutId,
  }) async {
    final db = await _source.database;
    final key = dayKey(day);
    await db.transaction((txn) async {
      final existing = await txn.query(
        'set_logs',
        columns: ['workout_id', 'logged_at'],
        where: 'def_id = ? AND day = ?',
        whereArgs: [defId, key],
        limit: 1,
      );
      final linked = workoutId ?? existing.firstOrNull?['workout_id'] as int?;
      final at =
          existing.firstOrNull?['logged_at'] as int? ??
          day.millisecondsSinceEpoch;
      await txn.delete(
        'set_logs',
        where: 'def_id = ? AND day = ?',
        whereArgs: [defId, key],
      );
      for (var i = 0; i < sets.length; i++) {
        await txn.insert('set_logs', {
          'def_id': defId,
          'day': key,
          'set_index': i,
          'kg': sets[i].kg,
          'amount': sets[i].amount,
          'logged_at': at,
          'workout_id': linked,
        });
      }
    });
  }

  Future<int?> sessionWorkout(int defId, DateTime day) async {
    final db = await _source.database;
    final rows = await db.query(
      'set_logs',
      columns: ['workout_id'],
      where: 'def_id = ? AND day = ?',
      whereArgs: [defId, dayKey(day)],
      limit: 1,
    );
    return rows.firstOrNull?['workout_id'] as int?;
  }

  Future<void> deleteSession(int defId, DateTime day) async {
    final db = await _source.database;
    await db.delete(
      'set_logs',
      where: 'def_id = ? AND day = ?',
      whereArgs: [defId, dayKey(day)],
    );
  }

  Future<List<SessionLog>> sessions(
    int defId, {
    DateTime? from,
    int? excludeWorkout,
  }) async {
    final db = await _source.database;
    final rows = await db.query(
      'set_logs',
      where: [
        'def_id = ?',
        if (from != null) 'day >= ?',
        if (excludeWorkout != null) '(workout_id IS NULL OR workout_id <> ?)',
        _visible(),
      ].join(' AND '),
      whereArgs: [defId, if (from != null) dayKey(from), ?excludeWorkout],
      orderBy: 'day ASC, set_index ASC, id ASC',
    );
    final byDay = <String, List<SetLog>>{};
    for (final row in rows) {
      byDay
          .putIfAbsent(row['day'] as String, () => [])
          .add(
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
      where: 'day = ? AND ${_visible()}',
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
        ExerciseKind.fromName(row['kind'] as String?): (row['total'] as num)
            .toDouble(),
  };

  Future<Map<ExerciseKind, double>> volumeOn(DateTime day) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT d.kind AS kind, $_setVolume AS total
      FROM set_logs s
      JOIN exercise_defs d ON d.id = s.def_id
      WHERE s.amount IS NOT NULL AND s.day = ? AND ${_visible('s.')}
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
      WHERE s.amount IS NOT NULL AND ${_visible('s.')}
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
      await txn.delete('day_swaps');
      if (resetDayNames) {
        await txn.update('program_days', {'name': ''});
      }
    });
  }
}
