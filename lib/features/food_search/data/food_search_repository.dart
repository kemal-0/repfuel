import 'package:custom_tracker/features/food_search/data/off_api.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:sqflite/sqflite.dart';

class FoodSearchRepository {
  const FoodSearchRepository(this._api, this._source);

  final OffApi _api;
  final AppDatabase _source;

  Future<Food?> lookupBarcode(String barcode) async {
    final cached = await _localByBarcode(barcode);
    if (cached != null) return cached;

    final remote = await _api.byBarcode(barcode);
    if (remote == null) return null;
    return cache(remote);
  }

  Future<List<Food>> searchLocal(String terms) async {
    final db = await _source.database;
    final needle = terms.trim().toLowerCase();
    if (needle.isEmpty) return const [];

    final rows = await db.query('foods', orderBy: 'source DESC, name ASC');
    return rows
        .map(Food.fromMap)
        .where(
          (food) =>
              food.name.toLowerCase().contains(needle) ||
              (food.brand?.toLowerCase().contains(needle) ?? false),
        )
        .toList();
  }

  Future<List<Food>> recent({int limit = 30}) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT f.*, MAX(e.logged_at) AS last_at
      FROM foods f
      JOIN entries e ON e.food_id = f.id
      GROUP BY f.id
      ORDER BY last_at DESC
      LIMIT ?
    ''',
      [limit],
    );
    return rows.map(Food.fromMap).toList();
  }

  Future<Food> cache(Food food) async {
    final db = await _source.database;

    if (food.barcode == null) {
      final existing = await db.query(
        'foods',
        where: 'name = ? AND source = ? AND barcode IS NULL',
        whereArgs: [food.name, food.source.wire],
        limit: 1,
      );
      if (existing.isNotEmpty) return Food.fromMap(existing.first);
      final id = await db.insert('foods', food.toMap()..remove('id'));
      return food.copyWith(id: id);
    }

    final id = await db.insert(
      'foods',
      food.toMap()..remove('id'),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return food.copyWith(id: id);
  }

  Future<List<Food>> allFoods() async {
    final db = await _source.database;
    final rows = await db.query('foods', orderBy: 'source DESC, name ASC');
    return rows.map(Food.fromMap).toList();
  }

  Future<int> entryCountFor(int foodId) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM entries WHERE food_id = ?',
      [foodId],
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<void> deleteFood(int foodId) async {
    final db = await _source.database;
    await db.delete('foods', where: 'id = ?', whereArgs: [foodId]);
  }

  Future<Food> saveCustom(Food food) async {
    final db = await _source.database;
    final map = food.toMap()..remove('id');
    if (food.id != null) {
      await db.update('foods', map, where: 'id = ?', whereArgs: [food.id]);
      return food;
    }
    final id = await db.insert('foods', map);
    return food.copyWith(id: id);
  }

  Future<Food?> _localByBarcode(String barcode) async {
    final db = await _source.database;
    final rows = await db.query(
      'foods',
      where: 'barcode = ?',
      whereArgs: [barcode],
      limit: 1,
    );
    return rows.isEmpty ? null : Food.fromMap(rows.first);
  }
}
