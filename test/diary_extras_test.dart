import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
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

    test('photos belong to their meal and day', () async {
      final db = await AppDatabase.instance.database;
      await db.delete('meal_photos');
      await db.insert('meal_photos', {
        'day': '2026-03-02',
        'meal': 'breakfast',
        'image_path': 'a.jpg',
        'taken_at': 1,
      });
      final photos = await diary.photosForDay(source);
      expect(photos['breakfast']!.single.imagePath, 'a.jpg');
      expect(await diary.photosForDay(target), isEmpty);
      await diary.removeMealPhoto(photos['breakfast']!.single);
      expect(await diary.photosForDay(source), isEmpty);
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
