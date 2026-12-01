import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/diary/diary_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  group('streaks', () {
    final today = DateTime(2026, 3, 10, 21);

    test('an unfinished today does not break the streak', () {
      expect(currentStreak({'2026-03-09', '2026-03-08'}, today), 2);
    });

    test('today counts when present', () {
      expect(currentStreak({'2026-03-10', '2026-03-09'}, today), 2);
    });

    test('a gap ends the streak', () {
      expect(currentStreak({'2026-03-08', '2026-03-07'}, today), 0);
    });

    test('crosses month ends', () {
      expect(
        currentStreak({'2026-03-01', '2026-02-28'}, DateTime(2026, 3, 1)),
        2,
      );
    });

    test('best finds the longest run', () {
      expect(
        bestStreak({
          '2026-01-01',
          '2026-01-02',
          '2026-01-03',
          '2026-02-10',
        }),
        3,
      );
      expect(bestStreak({}), 0);
    });
  });

  group('copy', () {
    final diary = DiaryRepository(AppDatabase.instance);
    final source = DateTime(2026, 3, 2, 8, 30);
    final target = DateTime(2026, 3, 5);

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
      await db.delete('day_goals');
      await diary.add(
        FoodEntry.text(
          name: 'Toast',
          calories: 200,
          protein: 5,
          carbs: 30,
          fat: 6,
          loggedAt: source,
          meal: 'Breakfast',
        ),
      );
    });

    test('keeps the meal and time on the new day', () async {
      await diary.copyItems(await diary.itemsForDay(source), target);
      final copied = (await diary.itemsForDay(target)).single;
      expect(copied.meal, 'breakfast');
      expect(copied.calories, 200);
      expect(copied.loggedAt, DateTime(2026, 3, 5, 8, 30));
    });

    test('undo removes only the copies', () async {
      final ids = await diary.copyItems(
        await diary.itemsForDay(source),
        target,
      );
      await diary.removeAll(ids);
      expect(await diary.itemsForDay(target), isEmpty);
      expect((await diary.itemsForDay(source)).length, 1);
    });

    test('a custom day target survives a settings refresh', () async {
      await diary.setDayGoal(source, calories: 3200, protein: 150);
      await diary.refreshGoal(source);
      final goal = await diary.goalFor(source);
      expect(goal.calories, 3200);
      expect(goal.custom, isTrue);
      await diary.clearDayGoal(source);
      expect((await diary.goalFor(source)).custom, isFalse);
    });

    test('My food only shows while the food exists', () async {
      final db = await AppDatabase.instance.database;
      final id = await db.insert('foods', {
        'name': 'Oats',
        'calories_per_100g': 380,
        'source': 'user',
      });
      await diary.add(
        FoodEntry.ofFood(
          Food.fromMap((await db.query('foods', where: 'id = $id')).first),
          grams: 80,
          loggedAt: source,
          meal: 'Breakfast',
        ),
      );
      var oats = (await diary.itemsForDay(source)).last;
      expect(oats.inFoods, isTrue);
      expect(oats.timeLabel, '08:30');
      await db.delete('foods', where: 'id = ?', whereArgs: [id]);
      oats = (await diary.itemsForDay(source)).last;
      expect(oats.inFoods, isFalse);
      expect(oats.tags, isEmpty);
    });

    test('only today and yesterday are editable', () {
      final now = DateTime(2026, 3, 10, 9);
      expect(isEditableDay(DateTime(2026, 3, 10), now: now), isTrue);
      expect(isEditableDay(DateTime(2026, 3, 9), now: now), isTrue);
      expect(isEditableDay(DateTime(2026, 3, 8), now: now), isFalse);
    });

    test('today is not judged yet', () async {
      final now = DateTime.now();
      await diary.copyItems(await diary.itemsForDay(source), now);
      expect(await diary.goalResults(now, now), isEmpty);
    });

    test('the target day gets a goal', () async {
      await diary.copyItems(await diary.itemsForDay(source), target);
      expect((await diary.goalResults(target, target)).length, 1);
    });
  });
}
