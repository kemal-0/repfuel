import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';
import 'package:custom_tracker/shared/name_key.dart';
import 'package:sqflite/sqflite.dart';

class FoodAiRepository {
  const FoodAiRepository(this._source);

  final AppDatabase _source;

  Future<void> logMeal(
    List<MealDraftItem> items, {
    required DateTime loggedAt,
    required String meal,
  }) async {
    if (items.isEmpty) return;
    final db = await _source.database;
    final settings = SettingsStore.instance;
    final goal = {
      'day': dayKey(loggedAt),
      'calorie_target': await settings.calorieTarget(),
      'protein_target': await settings.proteinTarget(),
      'mode': (await settings.goalMode()).name,
      'tolerance': await settings.goalTolerance(),
    };

    await db.transaction((txn) async {
      await txn.insert(
        'day_goals',
        goal,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      final known = {
        for (final row in await txn.query('foods')) nameKey(row['name'] as String): row,
      };
      final existingIds = known.values.map((row) => row['id']).toSet();

      for (final item in items) {
        final linked = item.foodId != null && existingIds.contains(item.foodId);
        if (!linked && !item.addToFoods) {
          await txn.insert(
            'entries',
            FoodEntry(
              meal: meal,
              grams: item.base,
              loggedAt: loggedAt,
              name: item.name,
              basis: item.basis,
              caloriesPer100g: item.per100.calories,
              proteinPer100g: item.per100.protein,
              carbsPer100g: item.per100.carbs,
              fatPer100g: item.per100.fat,
              micros: item.micros,
            ).toMap(),
          );
          continue;
        }

        final Food food;
        if (linked) {
          food = Food.fromMap(
            (await txn.query(
              'foods',
              where: 'id = ?',
              whereArgs: [item.foodId],
              limit: 1,
            )).first,
          );
        } else if (known.containsKey(nameKey(item.name))) {
          food = Food.fromMap(known[nameKey(item.name)]!);
        } else {
          final created = Food(
            name: item.name.trim(),
            brand: item.brand,
            caloriesPer100g: item.per100.calories,
            proteinPer100g: item.per100.protein,
            carbsPer100g: item.per100.carbs,
            fatPer100g: item.per100.fat,
            source: FoodSource.user,
            basis: item.basis,
            micros: item.micros,
          );
          final id = await txn.insert('foods', created.toMap()..remove('id'));
          food = created.copyWith(id: id);
          known[nameKey(item.name)] = food.toMap();
        }

        await txn.insert(
          'entries',
          FoodEntry.ofFood(
            food,
            grams: item.base,
            loggedAt: loggedAt,
            meal: meal,
          ).toMap(),
        );
      }
    });
  }

  Future<int> entryCount(int foodId) async {
    final db = await _source.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM entries WHERE food_id = ?',
      [foodId],
    );
    return rows.first['n'] as int;
  }

  Future<void> applyChanges(
    List<FoodChange> changes, {
    bool correctPast = false,
  }) async {
    final db = await _source.database;
    final removedImages = <String?>[];
    await db.transaction((txn) async {
      for (final change in changes.where((change) => change.selected)) {
        switch (change.action) {
          case FoodChangeAction.add:
            await txn.insert('foods', change.food!.toMap()..remove('id'));
          case FoodChangeAction.update:
            await txn.update(
              'foods',
              change.food!.toMap()..remove('id'),
              where: 'id = ?',
              whereArgs: [change.food!.id],
            );
            if (correctPast) {
              final food = change.food!;
              await txn.update(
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
          case FoodChangeAction.delete:
            removedImages.add(change.current!.imagePath);
            await txn.delete(
              'foods',
              where: 'id = ?',
              whereArgs: [change.current!.id],
            );
        }
      }
    });
    for (final name in removedImages) {
      await FoodImages.delete(name);
    }
  }
}
