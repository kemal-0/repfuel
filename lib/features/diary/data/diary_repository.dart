import 'dart:typed_data';

import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/meal_name.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';
import 'package:sqflite/sqflite.dart';

const unassignedMeal = 'Other';

String _trimAmount(double value) => value == value.roundToDouble()
    ? value.round().toString()
    : value.toStringAsFixed(1);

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
    required this.isCustom,
    required this.isText,
    required this.basis,
    required this.per100,
    this.micros,
    this.enteredAmount,
    this.enteredUnit,
    this.imagePath,
    this.imageUrl,
  });

  final int entryId;
  final int? foodId;
  final String name;
  final String? brand;
  final String? meal;
  final double grams;
  final double calories;
  final DateTime loggedAt;
  final bool isCustom;
  final bool isText;
  final FoodBasis basis;
  final Per100 per100;
  final Map<String, double>? micros;
  final double? enteredAmount;
  final AmountUnit? enteredUnit;
  final String? imagePath;
  final String? imageUrl;

  String get amountLabel {
    final base = '${grams.round()} ${basis.label}';
    if (enteredUnit == null ||
        enteredAmount == null ||
        enteredUnit == AmountUnit.grams ||
        enteredUnit == AmountUnit.millilitres) {
      return base;
    }
    return '${_trimAmount(enteredAmount!)} ${enteredUnit!.label} · $base';
  }

  String get detail => isText
      ? 'Quick entry'
      : [amountLabel, if (isCustom) 'My food' else ?brand].join(' · ');

  FoodEntry toEntry({DateTime? at, String? inMeal}) => FoodEntry(
    foodId: foodId,
    meal: inMeal ?? meal,
    grams: grams,
    loggedAt: at ?? loggedAt,
    name: name,
    brand: brand,
    isCustom: isCustom,
    isText: isText,
    basis: basis,
    caloriesPer100g: per100.calories,
    proteinPer100g: per100.protein,
    carbsPer100g: per100.carbs,
    fatPer100g: per100.fat,
    micros: micros,
    enteredAmount: enteredAmount,
    enteredUnit: enteredUnit,
  );
}

class MealPhoto {
  const MealPhoto({required this.id, required this.imagePath});

  final int id;
  final String imagePath;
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
    grams * calories_per_100g / 100.0 AS calories,
    grams * protein_per_100g / 100.0 AS protein,
    grams * carbs_per_100g / 100.0 AS carbs,
    grams * fat_per_100g / 100.0 AS fat
  ''';

  Future<int> add(FoodEntry entry) async {
    final db = await _source.database;
    await _stampGoal(db, entry.loggedAt);
    return db.insert('entries', entry.toMap());
  }

  Future<void> addAll(List<FoodEntry> entries) async {
    if (entries.isEmpty) return;
    final db = await _source.database;
    await _stampGoal(db, entries.first.loggedAt);
    await db.transaction((txn) async {
      for (final entry in entries) {
        await txn.insert('entries', entry.toMap());
      }
    });
  }

  Future<void> refreshGoal(DateTime day) async {
    final db = await _source.database;
    final settings = SettingsStore.instance;
    await db.insert('day_goals', {
      'day': dayKey(day),
      'calorie_target': await settings.calorieTarget(),
      'protein_target': await settings.proteinTarget(),
      'mode': (await settings.goalMode()).name,
      'tolerance': await settings.goalTolerance(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _stampGoal(Database db, DateTime day) async {
    final settings = SettingsStore.instance;
    await db.insert('day_goals', {
      'day': dayKey(day),
      'calorie_target': await settings.calorieTarget(),
      'protein_target': await settings.proteinTarget(),
      'mode': (await settings.goalMode()).name,
      'tolerance': await settings.goalTolerance(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<int> updateAmount(
    int entryId, {
    required double grams,
    double? enteredAmount,
    AmountUnit? enteredUnit,
  }) async {
    final db = await _source.database;
    return db.update(
      'entries',
      {
        'grams': grams,
        'entered_amount': enteredAmount,
        'entered_unit': enteredUnit?.name,
      },
      where: 'id = ?',
      whereArgs: [entryId],
    );
  }

  Future<int> updateText(
    int entryId, {
    required String name,
    required double calories,
    required double protein,
    required double carbs,
    required double fat,
  }) async {
    final db = await _source.database;
    return db.update(
      'entries',
      {
        'name': name,
        'calories_per_100g': calories,
        'protein_per_100g': protein,
        'carbs_per_100g': carbs,
        'fat_per_100g': fat,
      },
      where: 'id = ?',
      whereArgs: [entryId],
    );
  }

  Future<List<DiaryItem>> itemsForDay(DateTime day) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT e.*, e.grams * e.calories_per_100g / 100.0 AS calories,
             f.image_path AS food_image_path, f.image_url AS food_image_url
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
            entryId: row['id'] as int,
            foodId: row['food_id'] as int?,
            name: row['name'] as String,
            brand: row['brand'] as String?,
            meal: row['meal'] as String?,
            grams: (row['grams'] as num).toDouble(),
            calories: (row['calories'] as num?)?.toDouble() ?? 0,
            loggedAt: DateTime.fromMillisecondsSinceEpoch(
              row['logged_at'] as int,
            ),
            isCustom: row['is_custom'] == 1,
            isText: row['is_text'] == 1,
            basis: FoodBasis.parse(row['basis']),
            per100: Per100(
              calories: (row['calories_per_100g'] as num).toDouble(),
              protein: (row['protein_per_100g'] as num).toDouble(),
              carbs: (row['carbs_per_100g'] as num).toDouble(),
              fat: (row['fat_per_100g'] as num).toDouble(),
            ),
            micros: decodeMicros(row['micros']),
            enteredAmount: (row['entered_amount'] as num?)?.toDouble(),
            enteredUnit: AmountUnit.parse(row['entered_unit']),
            imagePath: row['food_image_path'] as String?,
            imageUrl: row['food_image_url'] as String?,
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

  Future<Map<String, double>> microsForDay(DateTime day) async {
    final items = await itemsForDay(day);
    final totals = <String, double>{};
    for (final item in items) {
      item.micros?.forEach((key, value) {
        totals[key] = (totals[key] ?? 0) + value * item.grams / 100;
      });
    }
    return totals;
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
    final rows = await db.rawQuery('''
      SELECT meal, MAX(logged_at) AS last_at
      FROM entries
      WHERE meal IS NOT NULL AND TRIM(meal) <> ''
      GROUP BY meal
      ORDER BY last_at DESC
    ''');
    return uniqueMealNames(rows.map((row) => (row['meal'] as String).trim()))
        .take(limit)
        .toList();
  }

  Future<DayTotals> totalsForDay(DateTime day) => totalsBetween(day, day);

  Future<Map<String, double>> caloriesByDay(DateTime from, DateTime to) async {
    final totals = await totalsByDay(from, to);
    return {for (final e in totals.entries) e.key: e.value.calories};
  }

  Future<Map<String, DayTotals>> totalsByDay(DateTime from, DateTime to) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT day, SUM(calories) AS calories, SUM(protein) AS protein,
             SUM(carbs) AS carbs, SUM(fat) AS fat
      FROM (SELECT day, $_nutrition FROM entries WHERE day BETWEEN ? AND ?)
      GROUP BY day
    ''',
      [dayKey(from), dayKey(to)],
    );
    return {for (final row in rows) row['day'] as String: _totals(row)};
  }

  Future<DayTotals> totalsBetween(DateTime from, DateTime to) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      '''
      SELECT SUM(calories) AS calories, SUM(protein) AS protein,
             SUM(carbs) AS carbs, SUM(fat) AS fat
      FROM (SELECT $_nutrition FROM entries WHERE day BETWEEN ? AND ?)
    ''',
      [dayKey(from), dayKey(to)],
    );
    return _totals(rows.first);
  }

  static DayTotals _totals(Map<String, Object?> row) => DayTotals(
    calories: (row['calories'] as num?)?.toDouble() ?? 0,
    protein: (row['protein'] as num?)?.toDouble() ?? 0,
    carbs: (row['carbs'] as num?)?.toDouble() ?? 0,
    fat: (row['fat'] as num?)?.toDouble() ?? 0,
  );

  Future<Map<String, DayGoal>> goalsBetween(DateTime from, DateTime to) async {
    final db = await _source.database;
    final rows = await db.query(
      'day_goals',
      where: 'day BETWEEN ? AND ?',
      whereArgs: [dayKey(from), dayKey(to)],
    );
    return {
      for (final row in rows)
        row['day'] as String: DayGoal(
          calories: row['calorie_target'] as int,
          protein: row['protein_target'] as int,
          mode: GoalMode.parse(row['mode']),
          tolerance: row['tolerance'] as int,
        ),
    };
  }

  Future<int> daysLoggedBetween(DateTime from, DateTime to) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(DISTINCT day) AS n FROM entries WHERE day BETWEEN ? AND ?',
      [dayKey(from), dayKey(to)],
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<Map<String, List<MealPhoto>>> photosForDay(DateTime day) async {
    final db = await _source.database;
    final rows = await db.query(
      'meal_photos',
      where: 'day = ?',
      whereArgs: [dayKey(day)],
      orderBy: 'taken_at ASC, id ASC',
    );
    final photos = <String, List<MealPhoto>>{};
    for (final row in rows) {
      (photos[row['meal'] as String] ??= []).add(
        MealPhoto(id: row['id'] as int, imagePath: row['image_path'] as String),
      );
    }
    return photos;
  }

  Future<void> addMealPhoto(DateTime day, String meal, Uint8List bytes) async {
    final name = await FoodImages.save(bytes);
    final db = await _source.database;
    await db.insert('meal_photos', {
      'day': dayKey(day),
      'meal': mealKey(meal),
      'image_path': name,
      'taken_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> removeMealPhoto(MealPhoto photo) async {
    final db = await _source.database;
    await db.delete('meal_photos', where: 'id = ?', whereArgs: [photo.id]);
    await FoodImages.delete(photo.imagePath);
  }

  Future<int> remove(int id) async {
    final db = await _source.database;
    return db.delete('entries', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<int>> copyItems(List<DiaryItem> items, DateTime to) async {
    if (items.isEmpty) return const [];
    final db = await _source.database;
    await _stampGoal(db, to);
    final ids = <int>[];
    await db.transaction((txn) async {
      for (final item in items) {
        final from = item.loggedAt;
        final at = DateTime(
          to.year,
          to.month,
          to.day,
          from.hour,
          from.minute,
          from.second,
        );
        ids.add(await txn.insert('entries', item.toEntry(at: at).toMap()));
      }
    });
    return ids;
  }

  Future<void> removeAll(List<int> ids) async {
    final db = await _source.database;
    await db.transaction((txn) async {
      for (final id in ids) {
        await txn.delete('entries', where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  Future<Map<String, GoalResult>> goalResults(
    DateTime from,
    DateTime to,
  ) async {
    final settings = SettingsStore.instance;
    final totals = await totalsByDay(from, to);
    final goals = await goalsBetween(from, to);
    final fallback = DayGoal(
      calories: await settings.calorieTarget(),
      protein: await settings.proteinTarget(),
      mode: await settings.goalMode(),
      tolerance: await settings.goalTolerance(),
    );
    final today = dayKey(DateTime.now());
    return {
      for (final entry in totals.entries)
        if (entry.key != today)
          entry.key: evaluateGoal(
            goals[entry.key] ?? fallback,
            entry.value.calories,
            entry.value.protein,
          ),
    };
  }
}
