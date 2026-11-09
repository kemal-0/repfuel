import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/models/weight_entry.dart';
import 'package:sqflite/sqflite.dart';

class WeightRepository {
  const WeightRepository(this._source);

  final AppDatabase _source;

  Future<void> log(WeightEntry entry) async {
    final db = await _source.database;
    await db.insert(
      'weights',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<WeightEntry>> all() async {
    final db = await _source.database;
    final rows = await db.query('weights', orderBy: 'day DESC');
    return rows.map(WeightEntry.fromMap).toList();
  }

  Future<void> update(int id, double kg) async {
    final db = await _source.database;
    await db.update('weights', {'kg': kg}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> restore(WeightEntry entry) async {
    final db = await _source.database;
    await db.insert('weights', {
      if (entry.id != null) 'id': entry.id,
      ...entry.toMap(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<WeightEntry>> since(DateTime? from) async {
    final db = await _source.database;
    final rows = from == null
        ? await db.query('weights', orderBy: 'day ASC')
        : await db.query(
            'weights',
            where: 'day >= ?',
            whereArgs: [dayKey(from)],
            orderBy: 'day ASC',
          );
    return rows.map(WeightEntry.fromMap).toList();
  }

  Future<WeightEntry?> latest() async {
    final db = await _source.database;
    final rows = await db.query('weights', orderBy: 'day DESC', limit: 1);
    return rows.isEmpty ? null : WeightEntry.fromMap(rows.first);
  }

  Future<int> remove(int id) async {
    final db = await _source.database;
    return db.delete('weights', where: 'id = ?', whereArgs: [id]);
  }
}
