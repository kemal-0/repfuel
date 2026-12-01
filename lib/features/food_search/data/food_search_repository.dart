import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/name_key.dart';

class FoodSearchRepository {
  const FoodSearchRepository(this._source);

  final AppDatabase _source;

  Future<List<Food>> searchLocal(String terms) async {
    final needle = nameKey(terms);
    if (needle.isEmpty) return const [];
    final foods = await rootFoods();
    return foods.where((food) => nameKey(food.name).contains(needle)).toList();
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
    final seen = <int>{};
    final roots = <Food>[];
    for (final food in rows.map(Food.fromMap)) {
      final root = food.parentId == null ? food : await byId(food.parentId!);
      if (root != null && seen.add(root.id!)) roots.add(root);
    }
    return roots;
  }

  Future<Food?> byId(int id) async {
    final db = await _source.database;
    final rows = await db.query(
      'foods',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Food.fromMap(rows.first);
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
    final rows = await db.query('foods', orderBy: 'name ASC, variant ASC');
    return rows.map(Food.fromMap).toList();
  }

  Future<List<Food>> rootFoods() async {
    final db = await _source.database;
    final rows = await db.query(
      'foods',
      where: 'parent_id IS NULL',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(Food.fromMap).toList();
  }

  Future<List<Food>> variantsOf(int foodId) async {
    final db = await _source.database;
    final rows = await db.query(
      'foods',
      where: 'parent_id = ?',
      whereArgs: [foodId],
      orderBy: 'id ASC',
    );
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

  Future<int> timesEaten(int foodId) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT COUNT(*) AS n FROM entries
      WHERE food_id = ? OR food_id IN (SELECT id FROM foods WHERE parent_id = ?)
    ''',
      [foodId, foodId],
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<Map<int, int>> timesEatenAll() async {
    final db = await _source.database;
    final rows = await db.rawQuery('''
      SELECT COALESCE(f.parent_id, f.id) AS root, COUNT(e.id) AS n
      FROM entries e JOIN foods f ON f.id = e.food_id
      GROUP BY root
    ''');
    return {for (final row in rows) row['root'] as int: row['n'] as int};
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

  Future<int> deleteFoods(Iterable<int> foodIds) async {
    final ids = foodIds.toList();
    if (ids.isEmpty) return 0;
    final db = await _source.database;
    final marks = List.filled(ids.length, '?').join(',');
    final where = 'id IN ($marks) OR parent_id IN ($marks)';
    final rows = await db.query(
      'foods',
      columns: ['image_path'],
      where: where,
      whereArgs: [...ids, ...ids],
    );
    final removed = await db.delete(
      'foods',
      where: 'id IN ($marks)',
      whereArgs: ids,
    );
    for (final row in rows) {
      await FoodImages.delete(row['image_path'] as String?);
    }
    return removed;
  }

  Future<int> deleteAllFoods() async {
    final db = await _source.database;
    final rows = await db.query('foods', columns: ['image_path']);
    await db.delete('foods', where: 'parent_id IS NOT NULL');
    final removed = await db.delete('foods');
    for (final row in rows) {
      await FoodImages.delete(row['image_path'] as String?);
    }
    return removed;
  }

  Future<Food> saveCustom(Food food) async {
    final db = await _source.database;
    final map = food.toMap()..remove('id');
    if (food.id != null) {
      await db.transaction((txn) async {
        await txn.update('foods', map, where: 'id = ?', whereArgs: [food.id]);
        if (food.parentId == null) {
          await txn.update(
            'foods',
            {'name': food.name, 'basis': food.basis.wire},
            where: 'parent_id = ?',
            whereArgs: [food.id],
          );
        }
      });
      return food;
    }
    final id = await db.insert('foods', map);
    return food.copyWith(id: id);
  }

  Future<void> saveVariants(
    Food parent,
    List<Food> variants, {
    List<int> removed = const [],
  }) async {
    final db = await _source.database;
    await db.transaction((txn) async {
      for (final id in removed) {
        await txn.delete('foods', where: 'id = ?', whereArgs: [id]);
      }
      for (final variant in variants) {
        final map = Food(
          id: variant.id,
          name: parent.name,
          caloriesPer100g: variant.caloriesPer100g,
          proteinPer100g: variant.proteinPer100g,
          carbsPer100g: variant.carbsPer100g,
          fatPer100g: variant.fatPer100g,
          source: FoodSource.user,
          basis: parent.basis,
          pieceSize: variant.pieceSize,
          cupGrams: variant.cupGrams,
          micros: variant.micros,
          parentId: parent.id,
          variant: variant.variant,
        ).toMap()..remove('id');
        if (variant.id == null) {
          await txn.insert('foods', map);
        } else {
          await txn.update(
            'foods',
            map,
            where: 'id = ?',
            whereArgs: [variant.id],
          );
        }
      }
    });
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
        'name': food.displayName,
        'calories_per_100g': food.caloriesPer100g,
        'protein_per_100g': food.proteinPer100g,
        'carbs_per_100g': food.carbsPer100g,
        'fat_per_100g': food.fatPer100g,
        'micros': encodeMicros(food.micros),
      },
      where: 'food_id = ?',
      whereArgs: [food.id],
    );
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
