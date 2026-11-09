import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:sqflite/sqflite.dart';

class MeasurementType {
  const MeasurementType({
    required this.id,
    required this.name,
    required this.position,
    this.latest,
    this.latestDay,
  });

  final int id;
  final String name;
  final int position;
  final double? latest;
  final DateTime? latestDay;
}

class MeasurementPoint {
  const MeasurementPoint({required this.day, required this.cm});
  final DateTime day;
  final double cm;
}

class MeasurementRecord {
  const MeasurementRecord({
    required this.id,
    required this.typeId,
    required this.day,
    required this.cm,
    required this.loggedAt,
  });

  final int id;
  final int typeId;
  final String day;
  final double cm;
  final int loggedAt;

  DateTime get date => DateTime.parse(day);
}

class MeasurementsRepository {
  const MeasurementsRepository(this._source);

  final AppDatabase _source;

  Future<List<MeasurementType>> types() async {
    final db = await _source.database;
    final rows = await db.rawQuery('''
      SELECT t.*,
             (SELECT m.cm FROM measurements m
              WHERE m.type_id = t.id ORDER BY m.day DESC LIMIT 1) AS latest,
             (SELECT m.day FROM measurements m
              WHERE m.type_id = t.id ORDER BY m.day DESC LIMIT 1) AS latest_day
      FROM measurement_types t
      ORDER BY t.position ASC, t.id ASC
    ''');
    return rows.map((row) {
      final day = row['latest_day'] as String?;
      return MeasurementType(
        id: row['id'] as int,
        name: row['name'] as String,
        position: row['position'] as int,
        latest: (row['latest'] as num?)?.toDouble(),
        latestDay: day == null ? null : DateTime.tryParse(day),
      );
    }).toList();
  }

  Future<void> addType(String name) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS next FROM measurement_types',
    );
    await db.insert('measurement_types', {
      'name': name.trim(),
      'position': (rows.first['next'] as int?) ?? 0,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> deleteType(int id) async {
    final db = await _source.database;
    await db.delete('measurement_types', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> log(int typeId, double cm, {DateTime? on}) async {
    final db = await _source.database;
    final when = on ?? DateTime.now();
    await db.insert('measurements', {
      'type_id': typeId,
      'cm': cm,
      'day': dayKey(when),
      'logged_at': when.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<MeasurementRecord>> records(int typeId) async {
    final db = await _source.database;
    final rows = await db.query(
      'measurements',
      where: 'type_id = ?',
      whereArgs: [typeId],
      orderBy: 'day DESC',
    );
    return rows
        .map(
          (row) => MeasurementRecord(
            id: row['id'] as int,
            typeId: row['type_id'] as int,
            day: row['day'] as String,
            cm: (row['cm'] as num).toDouble(),
            loggedAt: row['logged_at'] as int,
          ),
        )
        .toList();
  }

  Future<void> update(int id, double cm) async {
    final db = await _source.database;
    await db.update(
      'measurements',
      {'cm': cm},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> remove(int id) async {
    final db = await _source.database;
    await db.delete('measurements', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> restore(MeasurementRecord record) async {
    final db = await _source.database;
    await db.insert('measurements', {
      'id': record.id,
      'type_id': record.typeId,
      'cm': record.cm,
      'day': record.day,
      'logged_at': record.loggedAt,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<MeasurementPoint>> history(int typeId, {DateTime? from}) async {
    final db = await _source.database;
    final rows = from == null
        ? await db.query(
            'measurements',
            where: 'type_id = ?',
            whereArgs: [typeId],
            orderBy: 'day ASC',
          )
        : await db.query(
            'measurements',
            where: 'type_id = ? AND day >= ?',
            whereArgs: [typeId, dayKey(from)],
            orderBy: 'day ASC',
          );
    return rows
        .map(
          (row) => MeasurementPoint(
            day: DateTime.parse(row['day'] as String),
            cm: (row['cm'] as num).toDouble(),
          ),
        )
        .toList();
  }
}
