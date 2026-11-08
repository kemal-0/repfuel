import 'package:custom_tracker/shared/name_key.dart';

typedef Row = Map<String, Object?>;

class ConvertedTraining {
  const ConvertedTraining({
    required this.defs,
    required this.slots,
    required this.logs,
  });

  final List<Row> defs;
  final List<Row> slots;
  final List<Row> logs;
}

ConvertedTraining convertLegacyTraining(
  List<Row> exercises,
  List<Row> liftLogs,
) {
  final sorted = [...exercises]
    ..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
  final defIds = <String, int>{};
  final defs = <Row>[];
  final slots = <Row>[];
  final defOfExercise = <int, int>{};

  for (final row in sorted) {
    final name = (row['name'] as String).trim();
    final key = nameKey(name);
    final defId = defIds.putIfAbsent(key, () {
      final id = defs.length + 1;
      defs.add({'id': id, 'name': name, 'name_key': key, 'kind': 'weighted'});
      return id;
    });
    defOfExercise[row['id'] as int] = defId;
    slots.add({
      'id': row['id'],
      'day_id': row['day_id'],
      'def_id': defId,
      'sets': row['sets'],
      'target_min': row['reps'],
      'target_max': row['reps'],
      'rest_min': null,
      'rest_max': null,
      'position': row['position'],
    });
  }

  final latest = <String, Row>{};
  for (final row in liftLogs) {
    final defId = defOfExercise[row['exercise_id'] as int];
    if (defId == null) continue;
    final key = '$defId|${row['day']}';
    final current = latest[key];
    if (current == null || (row['id'] as int) > (current['id'] as int)) {
      latest[key] = {...row, 'def_id': defId};
    }
  }

  return ConvertedTraining(
    defs: defs,
    slots: slots,
    logs: [
      for (final row in latest.values)
        {
          'def_id': row['def_id'],
          'day': row['day'],
          'set_index': 0,
          'kg': row['kg'],
          'amount': null,
          'logged_at': row['logged_at'],
        },
    ],
  );
}
