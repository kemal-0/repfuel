import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/features/food_ai/data/food_ai_repository.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const rice = Food(
    id: 7,
    name: 'Rice',
    caloriesPer100g: 130,
    proteinPer100g: 2,
  );

  group('resolveMealItems', () {
    test('uses saved numbers for a match', () {
      final items = resolveMealItems(
        [
          {
            'food_id': 7,
            'name': 'rice',
            'grams': 200,
            'calories_per_100g': 999,
          },
        ],
        [rice],
      ).items;
      expect(items.single.foodId, 7);
      expect(items.single.per100.calories, 130);
    });

    test('ignores an id that does not exist', () {
      final items = resolveMealItems(
        [
          {
            'food_id': 99,
            'name': 'Soup',
            'grams': 300,
            'calories_per_100g': 40,
          },
        ],
        [rice],
      ).items;
      expect(items.single.foodId, isNull);
      expect(items.single.addToFoods, isTrue);
    });

    test('matches by name when no id is given', () {
      final items = resolveMealItems(
        [
          {
            'food_id': null,
            'name': 'RICE',
            'grams': 100,
            'calories_per_100g': 500,
          },
        ],
        [rice],
      ).items;
      expect(items.single.foodId, 7);
    });

    test('drops items that cannot be used', () {
      final items = resolveMealItems(
        [
          {'food_id': null, 'name': 'Mystery', 'grams': 100},
          {
            'food_id': null,
            'name': 'Bad',
            'grams': 100,
            'calories_per_100g': 3000,
          },
          {'food_id': 7, 'name': 'Rice', 'grams': 0},
          'junk',
        ],
        [rice],
      ).items;
      expect(items, isEmpty);
    });
  });

  test('reports items it could not use', () {
    final parsed = resolveMealItems(
      [
        {'food_id': null, 'name': 'Mystery', 'grams': 100},
        {'food_id': 99, 'name': '', 'grams': 100},
      ],
      [rice],
    );
    expect(parsed.items, isEmpty);
    expect(parsed.skipped, ['Mystery', 'An unknown food']);
  });

  test('a match needs only an id and grams', () {
    final parsed = resolveMealItems(
      [
        {'food_id': 7, 'grams': 150},
      ],
      [rice],
    );
    expect(parsed.items.single.name, 'Rice');
  });

  group('resolveFoodChanges', () {
    test('drops changes for unknown foods', () {
      final reply = resolveFoodChanges(
        {
          'comment': 'ok',
          'changes': [
            {'action': 'delete', 'food_id': 99},
            {
              'action': 'update',
              'food_id': 99,
              'name': 'X',
              'calories_per_100g': 10,
            },
            {'action': 'nonsense', 'food_id': 7},
          ],
        },
        [rice],
      );
      expect(reply.changes, isEmpty);
      expect(reply.comment, 'ok');
    });

    test('drops adds that would duplicate a food', () {
      final reply = resolveFoodChanges(
        {
          'comment': '',
          'changes': [
            {
              'action': 'add',
              'food_id': null,
              'name': 'RICE',
              'calories_per_100g': 10,
            },
            {
              'action': 'add',
              'food_id': null,
              'name': 'New',
              'calories_per_100g': 10,
            },
            {
              'action': 'add',
              'food_id': null,
              'name': 'new',
              'calories_per_100g': 10,
            },
          ],
        },
        [rice],
      );
      expect(reply.changes.single.food!.name, 'New');
    });

    test('keeps a valid update', () {
      final reply = resolveFoodChanges(
        {
          'comment': '',
          'changes': [
            {
              'action': 'update',
              'food_id': 7,
              'name': 'Rice',
              'calories_per_100g': 120,
            },
          ],
        },
        [rice],
      );
      expect(reply.changes.single.food!.caloriesPer100g, 120);
      expect(reply.changes.single.current!.caloriesPer100g, 130);
    });
  });

  group('logging', () {
    final repository = FoodAiRepository(AppDatabase.instance);
    final diary = DiaryRepository(AppDatabase.instance);
    final foods = FoodSearchRepository(AppDatabase.instance);
    final at = DateTime(2026, 3, 2, 12);

    MealDraftItem soup({bool add = true}) => MealDraftItem(
      name: 'Lentil soup',
      base: 300,
      per100: const Per100(calories: 50),
      addToFoods: add,
    );

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
      await databaseFactory.deleteDatabase(
        join(await getDatabasesPath(), 'calory_tracker.db'),
      );
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final db = await AppDatabase.instance.database;
      await db.delete('entries');
      await db.delete('foods');
    });

    test('a new food is added and linked', () async {
      await repository.logMeal([soup()], loggedAt: at, meal: 'Lunch');
      final item = (await diary.itemsForDay(at)).single;
      expect(item.foodId, isNotNull);
      expect(item.calories, 150);
      expect((await foods.allFoods()).length, 1);
    });

    test('a one-off stays out of the database', () async {
      await repository.logMeal([soup(add: false)], loggedAt: at, meal: 'Lunch');
      expect((await diary.itemsForDay(at)).single.foodId, isNull);
      expect(await foods.allFoods(), isEmpty);
    });

    test('duplicate new foods are added once', () async {
      await repository.logMeal([soup(), soup()], loggedAt: at, meal: 'Lunch');
      expect((await diary.itemsForDay(at)).length, 2);
      expect((await foods.allFoods()).length, 1);
    });

    test('a food deleted during review does not throw', () async {
      final item = MealDraftItem(
        foodId: 12345,
        name: 'Gone',
        base: 100,
        per100: const Per100(calories: 80),
      );
      await repository.logMeal([item], loggedAt: at, meal: 'Lunch');
      final logged = (await diary.itemsForDay(at)).single;
      expect(logged.foodId, isNull);
      expect(logged.calories, 80);
    });

    test('applies only selected changes', () async {
      final stored = await foods.saveCustom(
        const Food(name: 'Old', caloriesPer100g: 100, source: FoodSource.user),
      );
      await repository.applyChanges([
        FoodChange(
          action: FoodChangeAction.delete,
          current: stored,
          selected: false,
        ),
        FoodChange(
          action: FoodChangeAction.add,
          food: const Food(
            name: 'New',
            caloriesPer100g: 50,
            source: FoodSource.user,
          ),
        ),
      ]);
      expect((await foods.allFoods()).map((f) => f.name).toSet(), {
        'Old',
        'New',
      });
    });
  });
}
