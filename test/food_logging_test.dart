import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/legacy_training.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final diary = DiaryRepository(AppDatabase.instance);
  final foods = FoodSearchRepository(AppDatabase.instance);
  final day = DateTime(2026, 3, 2, 12);

  const milk = Food(
    name: 'Milk',
    barcode: '123',
    caloriesPer100g: 60,
    proteinPer100g: 3,
    basis: FoodBasis.millilitres,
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
    await db.delete('day_goals');
  });

  Future<Food> logged(Food food, double grams) async {
    final stored = await foods.cache(food);
    await diary.add(
      FoodEntry.ofFood(stored, grams: grams, loggedAt: day, meal: 'Lunch'),
    );
    return stored;
  }

  test('re-saving a barcode keeps its entries', () async {
    final first = await logged(milk, 200);
    final again = await foods.cache(milk);
    expect(again.id, first.id);
    expect((await diary.itemsForDay(day)).length, 1);
  });

  test('deleting a food keeps logged entries and numbers', () async {
    final stored = await logged(milk, 200);
    await foods.deleteFood(stored.id!);
    final item = (await diary.itemsForDay(day)).single;
    expect(item.foodId, isNull);
    expect(item.name, 'Milk');
    expect(item.calories, 120);
  });

  test('editing a food leaves past days alone', () async {
    final stored = await logged(milk, 100);
    await foods.saveCustom(
      Food(id: stored.id, name: 'Milk', caloriesPer100g: 90),
    );
    expect((await diary.totalsForDay(day)).calories, 60);
  });

  test('correction updates past entries', () async {
    final stored = await logged(milk, 100);
    await foods.applyCorrection(
      Food(id: stored.id, name: 'Whole milk', caloriesPer100g: 90),
    );
    final item = (await diary.itemsForDay(day)).single;
    expect(item.calories, 90);
    expect(item.name, 'Whole milk');
  });

  test('text meals count without a food', () async {
    await diary.add(
      FoodEntry.text(
        name: 'Birthday cake',
        calories: 450,
        protein: 5,
        loggedAt: day,
      ),
    );
    final totals = await diary.totalsForDay(day);
    expect(totals.calories, 450);
    expect(totals.protein, 5);
    expect((await foods.allFoods()), isEmpty);
    expect((await diary.itemsForDay(day)).single.isText, isTrue);
  });

  test('day goal is frozen when first logged', () async {
    await diary.add(FoodEntry.text(name: 'A', calories: 100, loggedAt: day));
    SharedPreferences.setMockInitialValues({'calorie_target': 3000});
    await diary.add(FoodEntry.text(name: 'B', calories: 100, loggedAt: day));
    final goals = await diary.goalsBetween(day, day);
    expect(goals.values.single.calories, 2000);
  });

  group('amounts', () {
    test('package values convert to per 100', () {
      expect(per100From(100, 33), closeTo(303.03, 0.01));
    });

    test('units convert to the base', () {
      expect(AmountUnit.litres.toBase(1.5), 1500);
      expect(AmountUnit.ounces.toBase(1), closeTo(28.35, 0.01));
      expect(AmountUnit.pieces.toBase(2, pieceSize: 60), 120);
      expect(AmountUnit.cups.toBase(1), 250);
      expect(AmountUnit.tablespoons.toBase(2), 30);
      expect(AmountUnit.cups.toBase(1, cupGrams: 90), 90);
      expect(AmountUnit.tablespoons.toBase(1, cupGrams: 250), 15);
      expect(AmountUnit.cups.fromBase(45, cupGrams: 90), 0.5);
      expect(
        AmountUnit.forBasis(FoodBasis.grams),
        isNot(contains(AmountUnit.cups)),
      );
      expect(
        AmountUnit.forBasis(FoodBasis.grams, cupGrams: 90),
        contains(AmountUnit.cups),
      );
    });

    test('offers units matching the food', () {
      expect(AmountUnit.forBasis(FoodBasis.grams), contains(AmountUnit.ounces));
      expect(
        AmountUnit.forBasis(FoodBasis.millilitres),
        contains(AmountUnit.litres),
      );
    });
  });

  group('goals', () {
    DayGoal goal(GoalMode mode) => DayGoal(
      calories: 2000,
      protein: 150,
      mode: mode,
      tolerance: 5,
    );

    test('cut allows being under', () {
      expect(evaluateGoal(goal(GoalMode.cut), 1500, 160), GoalResult.hit);
      expect(evaluateGoal(goal(GoalMode.cut), 200, 160), GoalResult.miss);
      expect(evaluateGoal(goal(GoalMode.cut), 2500, 160), GoalResult.miss);
    });

    test('bulk allows being over', () {
      expect(evaluateGoal(goal(GoalMode.bulk), 2600, 160), GoalResult.hit);
      expect(evaluateGoal(goal(GoalMode.bulk), 5000, 160), GoalResult.miss);
      expect(evaluateGoal(goal(GoalMode.bulk), 1500, 160), GoalResult.miss);
    });

    test('maintain needs the band', () {
      expect(evaluateGoal(goal(GoalMode.maintain), 2050, 160), GoalResult.hit);
      expect(evaluateGoal(goal(GoalMode.maintain), 2150, 160), GoalResult.near);
      expect(evaluateGoal(goal(GoalMode.maintain), 1500, 160), GoalResult.miss);
    });

    test('low protein stops a hit', () {
      expect(evaluateGoal(goal(GoalMode.cut), 1900, 100), GoalResult.miss);
      expect(evaluateGoal(goal(GoalMode.cut), 1900, 140), GoalResult.near);
    });
  });

  test('migrates a version 6 database', () async {
    final db = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        singleInstance: false,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      ),
    );
    await db.execute('''
      CREATE TABLE foods (
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, brand TEXT,
        barcode TEXT, source TEXT NOT NULL DEFAULT 'off', image_url TEXT,
        calories_per_100g REAL NOT NULL,
        protein_per_100g REAL NOT NULL DEFAULT 0,
        carbs_per_100g REAL NOT NULL DEFAULT 0,
        fat_per_100g REAL NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        food_id INTEGER REFERENCES foods(id) ON DELETE CASCADE,
        meal TEXT, grams REAL NOT NULL, logged_at INTEGER NOT NULL,
        day TEXT NOT NULL, ad_hoc_name TEXT, ad_hoc_calories_per_100g REAL,
        ad_hoc_protein_per_100g REAL, ad_hoc_carbs_per_100g REAL,
        ad_hoc_fat_per_100g REAL
      )
    ''');
    await db.execute('CREATE INDEX idx_entries_day ON entries(day)');
    final food = await db.insert('foods', {
      'name': 'Rice',
      'calories_per_100g': 130.0,
    });
    await db.insert('entries', {
      'food_id': food,
      'grams': 200.0,
      'logged_at': 1,
      'day': '2026-01-01',
    });

    await db.transaction(AppDatabase.migrateFoodSnapshots);

    final entry = (await db.query('entries')).single;
    expect(entry['name'], 'Rice');
    expect(entry['calories_per_100g'], 130.0);
    await db.delete('foods');
    final kept = (await db.query('entries')).single;
    expect(kept['food_id'], isNull);
    expect(kept['name'], 'Rice');
    await db.close();
  });

  test('legacy entries keep their numbers', () {
    final rows = convertLegacyEntries(
      [
        {
          'id': 1,
          'food_id': 7,
          'grams': 100.0,
          'logged_at': 1,
          'day': '2026-01-01',
        },
        {
          'id': 2,
          'food_id': null,
          'grams': 50.0,
          'logged_at': 2,
          'day': '2026-01-01',
          'ad_hoc_name': 'Soup',
          'ad_hoc_calories_per_100g': 40.0,
        },
      ],
      [
        {
          'id': 7,
          'name': 'Rice',
          'source': 'user',
          'calories_per_100g': 130.0,
          'protein_per_100g': 2.0,
        },
      ],
    );
    expect(rows[0]['name'], 'Rice');
    expect(rows[0]['calories_per_100g'], 130.0);
    expect(rows[0]['is_custom'], 1);
    expect(rows[1]['name'], 'Soup');
    expect(rows[1]['calories_per_100g'], 40.0);
    expect(rows[1]['food_id'], isNull);
  });
}
