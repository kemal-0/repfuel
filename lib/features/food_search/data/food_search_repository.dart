import 'dart:async';

import 'package:custom_tracker/features/food_search/data/off_api.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/name_key.dart';
import 'package:http/http.dart' as http;

class FoodSearchRepository {
  const FoodSearchRepository(this._api, this._source);

  final OffApi _api;
  final AppDatabase _source;

  Future<Food?> lookupBarcode(String barcode) async {
    final cached = await _localByBarcode(barcode);
    if (cached != null) return cached;

    final remote = await _api.byBarcode(barcode);
    if (remote == null) return null;
    final stored = await cache(remote);
    unawaited(_downloadImage(stored));
    return stored;
  }

  Future<List<Food>> searchLocal(String terms) async {
    final db = await _source.database;
    final needle = nameKey(terms);
    if (needle.isEmpty) return const [];

    final rows = await db.query('foods', orderBy: 'source DESC, name ASC');
    return rows
        .map(Food.fromMap)
        .where(
          (food) =>
              nameKey(food.name).contains(needle) ||
              nameKey(food.brand ?? '').contains(needle),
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

    final known = await _localByBarcode(food.barcode!);
    if (known != null) return known;
    final id = await db.insert('foods', food.toMap()..remove('id'));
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
    final rows = await db.query(
      'foods',
      columns: ['image_path'],
      where: 'id = ?',
      whereArgs: [foodId],
    );
    if (rows.isNotEmpty) {
      await FoodImages.delete(rows.first['image_path'] as String?);
    }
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

  Future<void> setPieceSize(int foodId, double size) async {
    final db = await _source.database;
    await db.update(
      'foods',
      {'piece_grams': size},
      where: 'id = ?',
      whereArgs: [foodId],
    );
  }

  Future<void> applyCorrection(Food food) async {
    final db = await _source.database;
    await db.update(
      'entries',
      {
        'name': food.name,
        'brand': food.brand,
        'calories_per_100g': food.caloriesPer100g,
        'protein_per_100g': food.proteinPer100g,
        'carbs_per_100g': food.carbsPer100g,
        'fat_per_100g': food.fatPer100g,
      },
      where: 'food_id = ?',
      whereArgs: [food.id],
    );
  }

  Future<void> _downloadImage(Food food) async {
    final url = food.imageUrl;
    if (url == null || food.id == null) return;
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return;
      final name = await FoodImages.save(response.bodyBytes);
      final db = await _source.database;
      await db.update(
        'foods',
        {'image_path': name},
        where: 'id = ?',
        whereArgs: [food.id],
      );
    } catch (_) {
      return;
    }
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
