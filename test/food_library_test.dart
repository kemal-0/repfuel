import 'dart:convert';
import 'dart:io';

import 'package:custom_tracker/features/food_library/data/food_library.dart';
import 'package:custom_tracker/features/food_library/data/food_library_repository.dart';
import 'package:custom_tracker/features/food_library/food_library_page.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/food_category.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _json = {
  'id': 'test',
  'name': 'Test foods',
  'version': 1,
  'foods': [
    {
      'name': 'Basmati rice',
      'category': 'grain',
      'basis': 'g',
      'cuisine': 'Indian',
      'variants': [
        {
          'variant': 'raw',
          'kcal': 360,
          'protein': 7.1,
          'carbs': 79,
          'fat': 0.9,
          'cup_g': 195,
          'micros': {'fiber_g': 1.3},
          'source': 'usda:169756',
        },
        {'variant': 'cooked', 'kcal': 130, 'protein': 2.7, 'carbs': 28},
      ],
    },
    {
      'name': 'Menemen',
      'category': 'dish',
      'cuisine': 'Turkish',
      'variants': [
        {'kcal': 95, 'protein': 5, 'carbs': 4, 'fat': 6.5},
      ],
    },
    {
      'name': 'Orange juice',
      'category': 'drink',
      'basis': 'ml',
      'variants': [
        {'kcal': 45, 'protein': 0.7, 'carbs': 10.4, 'piece_g': 250},
      ],
    },
    {'name': 'Broken', 'variants': []},
  ],
};

void main() {
  final library = FoodLibrary.fromJson(_json);
  final foods = FoodSearchRepository(AppDatabase.instance);

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.deleteDatabase(
      join(await getDatabasesPath(), 'calory_tracker.db'),
    );
  });

  group('parsing', () {
    test('reads foods and variants and skips empty ones', () {
      expect(library.foods.map((f) => f.name), [
        'Basmati rice',
        'Menemen',
        'Orange juice',
      ]);
      final rice = library.foods.first;
      expect(rice.category, FoodCategory.grain);
      expect(rice.variants.map((v) => v.label), ['raw', 'cooked']);
      expect(rice.main.cupGrams, 195);
      expect(rice.main.isUsda, isTrue);
      expect(library.foods[2].basis, FoodBasis.millilitres);
    });

    test('decodes gzipped and plain bytes alike', () {
      final plain = utf8.encode(jsonEncode(_json));
      expect(FoodLibrary.decode(plain).foods.length, 3);
      expect(FoodLibrary.decode(gzip.encode(plain)).foods.length, 3);
    });
  });

  group('selection', () {
    test('filters by search, cuisine and category', () {
      final selection = LibrarySelection(library.foods);
      expect(selection.visible(query: 'RICE').single.name, 'Basmati rice');
      expect(selection.visible(query: 'turkish').single.name, 'Menemen');
      expect(
        selection.visible(category: FoodCategory.drink).single.name,
        'Orange juice',
      );
      expect(selection.visible().length, 3);
    });

    test('select all and none act on the visible foods only', () {
      final selection = LibrarySelection(library.foods);
      selection.selectAll(selection.visible(category: FoodCategory.dish));
      expect(selection.chosen.map((f) => f.name), ['Menemen']);
      selection.selectAll(selection.visible());
      expect(selection.count, 3);
      selection.selectNone(selection.visible(query: 'juice'));
      expect(selection.chosen.map((f) => f.name), ['Basmati rice', 'Menemen']);
    });

    test('foods already owned cannot be selected', () {
      final selection = LibrarySelection(library.foods, existing: {'menemen'});
      final menemen = library.foods[1];
      selection.toggle(menemen);
      expect(selection.isSelected(menemen), isFalse);
      selection.selectAll(library.foods);
      expect(selection.count, 2);
      expect(selection.isExisting(menemen), isTrue);
    });

    test('toggling twice deselects and imports become existing', () {
      final selection = LibrarySelection(library.foods);
      final rice = library.foods.first;
      selection.toggle(rice);
      selection.toggle(rice);
      expect(selection.count, 0);
      selection.toggle(rice);
      selection.markImported([rice]);
      expect(selection.count, 0);
      expect(selection.isExisting(rice), isTrue);
    });
  });

  test('catalog keeps bundled sources and adds newer or new remote ones', () {
    const bundled = [
      LibrarySource(id: 'starter', name: 'Starter', path: 'a', bundled: true),
    ];
    final merged = mergeCatalog(bundled, const [
      LibrarySource(id: 'starter', name: 'Old', path: 'b'),
      LibrarySource(id: 'vegan', name: 'Vegan', path: 'c'),
    ]);
    expect(merged.map((s) => s.name), ['Starter', 'Vegan']);
    final newer = mergeCatalog(bundled, const [
      LibrarySource(id: 'starter', name: 'New', version: 2, path: 'd'),
    ]);
    expect(newer.single.name, 'New');
    expect(newer.single.bundled, isFalse);
  });

  group('import', () {
    late List<Uri> requests;
    late FoodLibraryRepository repository;

    setUp(() async {
      final db = await AppDatabase.instance.database;
      await db.delete('foods');
      requests = [];
      repository = FoodLibraryRepository(
        AppDatabase.instance,
        client: MockClient((request) async {
          requests.add(request.url);
          if (request.url.path.endsWith('index.json')) {
            return http.Response(
              jsonEncode({
                'databases': [
                  {'id': 'extra', 'name': 'Extra', 'path': 'x.json.gz'},
                ],
              }),
              200,
            );
          }
          if (request.url.path.endsWith('x.json.gz')) {
            return http.Response.bytes(
              gzip.encode(utf8.encode(jsonEncode(_json))),
              200,
            );
          }
          return http.Response('missing', 404);
        }),
        loadAsset: (_) async => utf8.encode(jsonEncode(_json)),
      );
    });

    test('inserts roots with variants and macros', () async {
      final result = await repository.import(library.foods.take(2).toList());
      expect(result.added.length, 2);
      expect(result.skipped, 0);

      final roots = await foods.rootFoods();
      expect(roots.map((f) => f.name), ['Basmati rice', 'Menemen']);
      final rice = roots.first;
      expect(rice.variant, 'raw');
      expect(rice.caloriesPer100g, 360);
      expect(rice.cupGrams, 195);
      expect(rice.micros, {'fiber_g': 1.3});
      expect(rice.category, FoodCategory.grain);
      expect(rice.imageUrl, isNull);
      expect(rice.source, FoodSource.user);

      final variants = await foods.variantsOf(rice.id!);
      expect(variants.single.variant, 'cooked');
      expect(variants.single.caloriesPer100g, 130);
      expect(result.added[rice.id], library.foods.first);
    });

    test('skips foods already owned, ignoring case', () async {
      await foods.saveCustom(const Food(name: 'MENEMEN', caloriesPer100g: 100));
      expect(await repository.existingKeys(), {'menemen'});

      final result = await repository.import(library.foods);
      expect(result.added.length, 2);
      expect(result.skipped, 1);
      final again = await repository.import(library.foods);
      expect(again.added, isEmpty);
      expect(again.skipped, 3);
      expect((await foods.rootFoods()).length, 3);
    });

    test('loads the bundled source and remote ones from the catalog', () async {
      final bundled = await repository.load(
        FoodLibraryRepository.bundled.first,
      );
      expect(bundled.foods.length, 3);

      final sources = await repository.catalog();
      expect(sources.map((s) => s.id), ['starter', 'extra']);
      final remote = await repository.load(sources.last);
      expect(remote.foods.length, 3);
      expect(
        requests.last.toString(),
        '${FoodLibraryRepository.repositoryRaw}/x.json.gz',
      );
    });

    test('a failing catalog falls back to the bundled list', () async {
      final offline = FoodLibraryRepository(
        AppDatabase.instance,
        client: MockClient((_) async => throw const SocketException('down')),
      );
      expect(await offline.catalog(), FoodLibraryRepository.bundled);
    });

    test('mass deletion removes chosen foods with their variants', () async {
      final result = await repository.import(library.foods);
      final rice = result.added.entries
          .firstWhere((e) => e.value.name == 'Basmati rice')
          .key;
      await foods.deleteFoods([rice]);
      final db = await AppDatabase.instance.database;
      expect((await db.query('foods')).length, 2);

      expect(await foods.deleteAllFoods(), 2);
      expect(await db.query('foods'), isEmpty);
    });
  });

  testWidgets('the import screen filters, selects and imports', (tester) async {
    final repository = FoodLibraryRepository(
      AppDatabase.instance,
      client: MockClient((_) async => http.Response('missing', 404)),
      loadAsset: (_) async => utf8.encode(jsonEncode(_json)),
    );
    await tester.runAsync(() async {
      final db = await AppDatabase.instance.database;
      await db.delete('foods');
      await foods.saveCustom(const Food(name: 'Menemen', caloriesPer100g: 90));
    });

    Future<void> settle() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      MaterialApp(home: FoodLibraryPage(repository: repository)),
    );
    await settle();

    expect(find.textContaining('Already in your foods'), findsOneWidget);
    expect(find.text('Select foods to import'), findsOneWidget);

    await tester.tap(find.text('🥤 Drinks'));
    await tester.pumpAndSettle();
    expect(find.text('Basmati rice'), findsNothing);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Select all'));
    await tester.pumpAndSettle();
    expect(find.text('Import 2 foods'), findsOneWidget);
    await tester.tap(find.text('Basmati rice'));
    await tester.pumpAndSettle();
    expect(find.text('Import 1 food'), findsOneWidget);

    await tester.tap(find.text('Import 1 food'));
    await settle();
    await settle();

    expect(find.text('Imported 1 food'), findsOneWidget);
    final names = await tester.runAsync(
      () async => [for (final f in await foods.rootFoods()) f.name],
    );
    expect(names, ['Menemen', 'Orange juice']);
  });

  test('the bundled starter asset parses and is sane', () {
    final file = File('assets/food_dbs/starter.json.gz');
    final starter = FoodLibrary.decode(file.readAsBytesSync());
    expect(starter.foods.length, greaterThan(800));
    final keys = starter.foods.map((f) => f.key).toSet();
    expect(keys.length, starter.foods.length);
    for (final food in starter.foods) {
      expect(food.category, isNotNull, reason: food.name);
      for (final variant in food.variants) {
        expect(variant.calories, inInclusiveRange(0, 910), reason: food.name);
      }
    }
  });
}
