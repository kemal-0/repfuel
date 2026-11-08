import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/meal_name.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';

const unassignedMeal = 'Other';

class DiaryItem {
  const DiaryItem({
    required this.entryId,
    required this.foodId,
    required this.name,
    required this.brand,
    required this.meal,
    required this.grams,
    required this.calories,
    required this.loggedAt,
    required this.isAdHoc,
    required this.isCustom,
    this.adHocName,
    this.adHocCaloriesPer100g,
    this.adHocProteinPer100g,
    this.adHocCarbsPer100g,
    this.adHocFatPer100g,
  });

  final int entryId;
  final int? foodId;
  final String name;
  final String? brand;
  final String? meal;
  final double grams;
  final double calories;
  final DateTime loggedAt;
  final bool isAdHoc;
  final bool isCustom;
  final String? adHocName;
  final double? adHocCaloriesPer100g;
  final double? adHocProteinPer100g;
  final double? adHocCarbsPer100g;
  final double? adHocFatPer100g;
}

class MealGroup {
  const MealGroup({
    required this.name,
    required this.items,
    required this.calories,
  });

  final String name;
  final List<DiaryItem> items;
  final double calories;
}

class DayTotals {
  const DayTotals({
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  static const empty = DayTotals(calories: 0, protein: 0, carbs: 0, fat: 0);

  final double calories;
  final double protein;
  final double carbs;
  final double fat;
}

class DiaryRepository {
  const DiaryRepository(this._source);

  final AppDatabase _source;

  static const _nutrition = '''
    e.grams * COALESCE(f.calories_per_100g, e.ad_hoc_calories_per_100g, 0) / 100.0 AS calories,
    e.grams * COALESCE(f.protein_per_100g, e.ad_hoc_protein_per_100g, 0) / 100.0 AS protein,
    e.grams * COALESCE(f.carbs_per_100g, e.ad_hoc_carbs_per_100g, 0) / 100.0 AS carbs,
    e.grams * COALESCE(f.fat_per_100g, e.ad_hoc_fat_per_100g, 0) / 100.0 AS fat
  ''';

  Future<int> add(FoodEntry entry) async {
    final db = await _source.database;
    return db.insert('entries', entry.toMap());
  }

  Future<int> updateGrams(int entryId, double grams) async {
    final db = await _source.database;
    return db.update(
      'entries',
      {'grams': grams},
      where: 'id = ?',
      whereArgs: [entryId],
    );
  }

  Future<List<DiaryItem>> itemsForDay(DateTime day) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT e.id AS entry_id,
             e.food_id AS food_id,
             COALESCE(f.name, e.ad_hoc_name, 'Unknown') AS name,
             f.brand AS brand,
             e.meal AS meal,
             e.grams AS grams,
             e.logged_at AS logged_at,
             e.ad_hoc_name AS ad_hoc_name,
             e.ad_hoc_calories_per_100g AS ad_hoc_calories_per_100g,
             e.ad_hoc_protein_per_100g AS ad_hoc_protein_per_100g,
             e.ad_hoc_carbs_per_100g AS ad_hoc_carbs_per_100g,
             e.ad_hoc_fat_per_100g AS ad_hoc_fat_per_100g,
             e.food_id IS NULL AS is_ad_hoc,
             COALESCE(f.source, 'off') AS source,
             $_nutrition
      FROM entries e
      LEFT JOIN foods f ON f.id = e.food_id
      WHERE e.day = ?
      ORDER BY e.logged_at ASC, e.id ASC
    ''',
      [dayKey(day)],
    );
    return rows
        .map(
          (row) => DiaryItem(
            entryId: row['entry_id'] as int,
            foodId: row['food_id'] as int?,
            name: row['name'] as String,
            brand: row['brand'] as String?,
            meal: row['meal'] as String?,
            grams: (row['grams'] as num).toDouble(),
            calories: (row['calories'] as num?)?.toDouble() ?? 0,
            loggedAt: DateTime.fromMillisecondsSinceEpoch(
              row['logged_at'] as int,
            ),
            isAdHoc: (row['is_ad_hoc'] as int) == 1,
            isCustom: row['source'] == 'user',
            adHocName: row['ad_hoc_name'] as String?,
            adHocCaloriesPer100g:
                (row['ad_hoc_calories_per_100g'] as num?)?.toDouble(),
            adHocProteinPer100g:
                (row['ad_hoc_protein_per_100g'] as num?)?.toDouble(),
            adHocCarbsPer100g:
                (row['ad_hoc_carbs_per_100g'] as num?)?.toDouble(),
            adHocFatPer100g: (row['ad_hoc_fat_per_100g'] as num?)?.toDouble(),
          ),
        )
        .toList();
  }

  Future<List<MealGroup>> mealsForDay(DateTime day) async {
    final items = await itemsForDay(day);
    final order = <String>[];
    final grouped = <String, List<DiaryItem>>{};

    final names = <String, String>{};

    for (final item in items) {
      final name = item.meal?.trim().isNotEmpty == true
          ? item.meal!.trim()
          : unassignedMeal;
      final key = mealKey(name);
      if (!grouped.containsKey(key)) {
        grouped[key] = [];
        names[key] = displayMealName(name);
        order.add(key);
      }
      grouped[key]!.add(item);
    }

    return [
      for (final key in order)
        MealGroup(
          name: names[key]!,
          items: grouped[key]!,
          calories: grouped[key]!.fold<double>(
            0,
            (sum, item) => sum + item.calories,
          ),
        ),
    ];
  }

  Future<List<String>> mealNamesForDay(DateTime day) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT meal, MIN(logged_at) AS first_at
      FROM entries
      WHERE day = ? AND meal IS NOT NULL AND TRIM(meal) <> ''
      GROUP BY meal
      ORDER BY first_at ASC
    ''',
      [dayKey(day)],
    );
    return uniqueMealNames(rows.map((row) => (row['meal'] as String).trim()));
  }

  Future<List<String>> recentMealNames({int limit = 8}) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT meal, MAX(logged_at) AS last_at
      FROM entries
      WHERE meal IS NOT NULL AND TRIM(meal) <> ''
      GROUP BY meal
      ORDER BY last_at DESC
    ''',
    );
    return uniqueMealNames(
      rows.map((row) => (row['meal'] as String).trim()),
    ).take(limit).toList();
  }

  Future<DayTotals> totalsForDay(DateTime day) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT SUM(calories) AS calories, SUM(protein) AS protein,
             SUM(carbs) AS carbs, SUM(fat) AS fat
      FROM (
        SELECT $_nutrition
        FROM entries e
        LEFT JOIN foods f ON f.id = e.food_id
        WHERE e.day = ?
      )
    ''',
      [dayKey(day)],
    );
    final row = rows.first;
    return DayTotals(
      calories: (row['calories'] as num?)?.toDouble() ?? 0,
      protein: (row['protein'] as num?)?.toDouble() ?? 0,
      carbs: (row['carbs'] as num?)?.toDouble() ?? 0,
      fat: (row['fat'] as num?)?.toDouble() ?? 0,
    );
  }

  Future<Map<String, double>> caloriesByDay(DateTime from, DateTime to) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT day, SUM(calories) AS calories FROM (
        SELECT e.day AS day, $_nutrition
        FROM entries e
        LEFT JOIN foods f ON f.id = e.food_id
        WHERE e.day BETWEEN ? AND ?
      )
      GROUP BY day
    ''',
      [dayKey(from), dayKey(to)],
    );
    return {
      for (final row in rows)
        row['day'] as String: (row['calories'] as num?)?.toDouble() ?? 0,
    };
  }

  Future<DayTotals> totalsBetween(DateTime from, DateTime to) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT SUM(calories) AS calories, SUM(protein) AS protein,
             SUM(carbs) AS carbs, SUM(fat) AS fat
      FROM (
        SELECT $_nutrition
        FROM entries e
        LEFT JOIN foods f ON f.id = e.food_id
        WHERE e.day BETWEEN ? AND ?
      )
    ''',
      [dayKey(from), dayKey(to)],
    );
    final row = rows.first;
    return DayTotals(
      calories: (row['calories'] as num?)?.toDouble() ?? 0,
      protein: (row['protein'] as num?)?.toDouble() ?? 0,
      carbs: (row['carbs'] as num?)?.toDouble() ?? 0,
      fat: (row['fat'] as num?)?.toDouble() ?? 0,
    );
  }

  Future<int> daysLoggedBetween(DateTime from, DateTime to) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(DISTINCT day) AS n FROM entries WHERE day BETWEEN ? AND ?',
      [dayKey(from), dayKey(to)],
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<int> remove(int id) async {
    final db = await _source.database;
    return db.delete('entries', where: 'id = ?', whereArgs: [id]);
  }
}
