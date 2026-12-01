import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final backup = BackupService.instance;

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
    await db.delete('presets');
    await db.delete('workouts');
    await db.delete('foods');
    await db.delete('weights');
    await db.delete('day_goals');
    await db.delete('set_logs');
    await db.delete('exercise_defs');
    await db.insert('foods', {
      'id': 1,
      'name': 'Milk',
      'barcode': '111',
      'calories_per_100g': 60,
    });
    await db.insert('foods', {
      'id': 2,
      'name': 'Bread',
      'calories_per_100g': 250,
    });
    await db.insert('foods', {
      'id': 3,
      'name': 'Unused',
      'calories_per_100g': 10,
    });
    await _entry(db, 1, 1, '2026-03-01');
    await _entry(db, 2, 2, '2026-03-10');
    await db.insert('weights', {'day': '2026-03-01', 'kg': 80, 'logged_at': 1});
    await db.insert('weights', {'day': '2026-03-10', 'kg': 79, 'logged_at': 2});
  });

  Map<String, Object?> dataOf(List<int> zip) {
    final file = ZipDecoder()
        .decodeBytes(zip)
        .files
        .firstWhere((f) => f.name == 'data.json');
    return jsonDecode(utf8.decode(file.readBytes()!)) as Map<String, Object?>;
  }

  Future<List<int>> export(
    Set<BackupSection> sections, {
    DateTime? from,
    DateTime? to,
    String passphrase = '',
  }) => backup.exportBytes(
    BackupOptions(sections: sections, from: from, to: to),
    passphrase: passphrase,
  );

  Future<int> count(String table) async {
    final db = await AppDatabase.instance.database;
    return (await db.query(table)).length;
  }

  test('merged variants are remapped to their parent', () async {
    final db = await AppDatabase.instance.database;
    await db.insert('foods', {
      'id': 10,
      'name': 'Chicken',
      'calories_per_100g': 165,
    });
    await db.insert('foods', {
      'id': 11,
      'name': 'Chicken',
      'calories_per_100g': 200,
      'parent_id': 10,
      'variant': 'Fried',
    });
    await _entry(db, 3, 11, '2026-03-02');
    final bytes = await export({BackupSection.diary});
    final foods = dataOf(bytes)['foods'] as List;
    expect(foods.map((f) => f['id']), containsAll([10, 11]));

    await db.delete('entries');
    await db.delete('foods');
    await db.insert('foods', {
      'id': 50,
      'name': 'Other',
      'calories_per_100g': 1,
    });
    await backup.import(bytes);

    final parent = (await db.query(
      'foods',
      where: "name = 'Chicken' AND parent_id IS NULL",
    )).single;
    final variant = (await db.query(
      'foods',
      where: "variant = 'Fried'",
    )).single;
    expect(variant['parent_id'], parent['id']);
    final entry = (await db.query(
      'entries',
      where: "day = '2026-03-02'",
    )).single;
    expect(entry['food_id'], variant['id']);
  });

  test('presets round trip with remapped ids', () async {
    final db = await AppDatabase.instance.database;
    final preset = await db.insert('presets', {
      'name': 'Breakfast bowl',
      'image_path': 'bowl.jpg',
      'position': 1,
    });
    await db.insert('preset_items', {
      'preset_id': preset,
      'food_id': 2,
      'grams': 120,
      'entered_amount': 2,
      'entered_unit': 'slice',
      'position': 0,
    });
    final bytes = await export({BackupSection.foods});
    expect(dataOf(bytes)['presets'], hasLength(1));

    await db.delete('presets');
    await backup.import(bytes);

    final restored = (await db.query('presets')).single;
    expect(restored['name'], 'Breakfast bowl');
    final item = (await db.query('preset_items')).single;
    expect(item['preset_id'], restored['id']);
    expect(item['food_id'], 2);
    expect(item['grams'], 120);
    expect(item['entered_unit'], 'slice');
  });

  test('workouts round trip and unsaved ones are excluded', () async {
    final db = await AppDatabase.instance.database;
    await db.delete('workouts');
    await db.delete('exercise_defs');
    final def = await db.insert('exercise_defs', {
      'name': 'Squat',
      'name_key': 'squat',
    });
    final saved = await db.insert('workouts', {
      'day': '2026-03-01',
      'weekday': 7,
      'name': 'Legs',
      'started_at': 1,
      'saved': 1,
    });
    final draft = await db.insert('workouts', {
      'day': '2026-03-02',
      'weekday': 1,
      'started_at': 2,
      'saved': 0,
    });
    Future<void> log(int? workout, String day) => db.insert('set_logs', {
      'def_id': def,
      'day': day,
      'logged_at': 1,
      'kg': 100,
      'amount': 5,
      'workout_id': workout,
    });
    await log(saved, '2026-03-01');
    await log(draft, '2026-03-02');
    await log(null, '2026-03-03');

    final bytes = await export({BackupSection.training});
    final data = dataOf(bytes);
    expect(data['workouts'], hasLength(1));
    expect(data['set_logs'], hasLength(2));

    await db.delete('workouts');
    await backup.import(bytes);

    final workout = (await db.query('workouts')).single;
    expect(workout['name'], 'Legs');
    final logs = await db.query('set_logs', orderBy: 'day');
    expect(logs, hasLength(2));
    expect(logs.first['workout_id'], workout['id']);
    expect(logs.last['workout_id'], isNull);
  });

  test('old document with meal photos still restores', () async {
    final doc = {
      'format': 4,
      'manifest': {
        'sections': ['diary', 'weights'],
        'from': null,
        'to': null,
      },
      'entries': [
        {
          'id': 1,
          'food_id': null,
          'grams': 100,
          'logged_at': 5,
          'day': '2025-01-01',
          'name': 'Snack',
          'calories_per_100g': 400,
        },
      ],
      'day_goals': <Object>[],
      'meal_photos': [
        {
          'id': 1,
          'day': '2025-01-01',
          'meal': 'lunch',
          'image_path': 'a.jpg',
          'taken_at': 1,
        },
      ],
      'weights': [
        {'id': 1, 'day': '2025-01-01', 'kg': 70, 'logged_at': 1},
      ],
    };
    await backup.import(utf8.encode(jsonEncode(doc)));
    final db = await AppDatabase.instance.database;
    expect(await count('entries'), 1);
    expect((await db.query('entries')).single['name'], 'Snack');
  });

  test('export contains only ticked sections', () async {
    final data = dataOf(await export({BackupSection.weights}));
    expect(data['format'], 5);
    expect(data['weights'], hasLength(2));
    expect(data.containsKey('entries'), isFalse);
    expect(data.containsKey('foods'), isFalse);
    expect(data.containsKey('settings'), isFalse);
    expect((data['manifest'] as Map)['sections'], ['weights']);
  });

  test('date range filters dated rows', () async {
    final data = dataOf(
      await export(
        {BackupSection.weights},
        from: DateTime(2026, 3, 5),
        to: DateTime(2026, 3, 31),
      ),
    );
    expect((data['weights'] as List).single['day'], '2026-03-10');
    expect((data['manifest'] as Map)['from'], '2026-03-05');
  });

  test('diary export carries referenced foods only', () async {
    final data = dataOf(await export({BackupSection.diary}));
    final foods = (data['foods'] as List).map((f) => f['name']).toSet();
    expect(foods, {'Milk', 'Bread'});
    final ranged = dataOf(
      await export({BackupSection.diary}, to: DateTime(2026, 3, 5)),
    );
    expect((ranged['foods'] as List).single['name'], 'Milk');
  });

  test('weights-only restore leaves entries and foods alone', () async {
    final bytes = await export({BackupSection.weights});
    final db = await AppDatabase.instance.database;
    await db.update('weights', {'kg': 1});
    await backup.import(bytes);
    expect((await db.query('weights', orderBy: 'day')).first['kg'], 80);
    expect(await count('entries'), 2);
    expect(await count('foods'), 3);
  });

  test('ranged restore leaves rows outside the range', () async {
    final bytes = await export(
      {BackupSection.weights, BackupSection.diary},
      from: DateTime(2026, 3, 1),
      to: DateTime(2026, 3, 5),
    );
    final db = await AppDatabase.instance.database;
    await db.update('weights', {'kg': 1});
    await db.delete('foods', where: 'id = 1');
    await backup.import(bytes);
    final weights = await db.query('weights', orderBy: 'day');
    expect(weights.map((w) => w['kg']), [80, 1]);
    expect(await count('entries'), 2);
    final entry = (await db.query(
      'entries',
      where: "day = '2026-03-01'",
    )).single;
    final food = (await db.query('foods', where: "barcode = '111'")).single;
    expect(entry['food_id'], food['id']);
    expect(await count('foods'), 3);
  });

  test('foods restore keeps entries linked', () async {
    final bytes = await export({BackupSection.foods});
    await backup.import(bytes);
    final db = await AppDatabase.instance.database;
    expect(await count('foods'), 3);
    final ids = (await db.query(
      'entries',
      orderBy: 'id',
    )).map((e) => e['food_id']).toList();
    expect(ids, [1, 2]);
  });

  test('format 1 document still restores', () async {
    final doc = {
      'format': 1,
      'foods': [
        {
          'id': 7,
          'name': 'Rice',
          'calories_per_100g': 130,
          'protein_per_100g': 2.5,
        },
      ],
      'entries': [
        {
          'id': 1,
          'food_id': 7,
          'grams': 100,
          'logged_at': 5,
          'day': '2025-01-01',
        },
        {
          'id': 2,
          'food_id': null,
          'grams': 50,
          'logged_at': 6,
          'day': '2025-01-01',
          'ad_hoc_name': 'Snack',
          'ad_hoc_calories_per_100g': 400,
        },
      ],
      'weights': [
        {'id': 1, 'day': '2025-01-01', 'kg': 70, 'logged_at': 1},
      ],
    };
    final summary = await backup.import(utf8.encode(jsonEncode(doc)));
    expect(summary.foods, 1);
    final db = await AppDatabase.instance.database;
    expect(await count('foods'), 1);
    final entries = await db.query('entries', orderBy: 'id');
    expect(entries.map((e) => e['name']), ['Rice', 'Snack']);
    expect(entries.first['calories_per_100g'], 130);
    expect(entries.last['calories_per_100g'], 400);
    expect(await count('weights'), 1);
  });

  test('encrypted round trip and wrong password', () async {
    final bytes = await export({BackupSection.weights}, passphrase: 'pw');
    expect(backup.isEncrypted(bytes), isTrue);
    await expectLater(
      backup.read(bytes, passphrase: 'nope'),
      throwsA(isA<BackupException>()),
    );
    await expectLater(backup.read(bytes), throwsA(isA<BackupException>()));
    final db = await AppDatabase.instance.database;
    await db.delete('weights');
    await backup.import(bytes, passphrase: 'pw');
    expect(await count('weights'), 2);
  });
}

Future<void> _entry(Database db, int id, int foodId, String day) =>
    db.insert('entries', {
      'id': id,
      'food_id': foodId,
      'grams': 100,
      'logged_at': id,
      'day': day,
      'name': 'x',
      'calories_per_100g': 10,
    });
