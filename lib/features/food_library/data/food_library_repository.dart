import 'dart:convert';

import 'package:custom_tracker/features/food_library/data/food_library.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/name_key.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class ImportResult {
  const ImportResult({required this.added, required this.skipped});

  final Map<int, LibraryFood> added;
  final int skipped;
}

class FoodLibraryRepository {
  FoodLibraryRepository(
    this._source, {
    http.Client? client,
    Future<List<int>> Function(String asset)? loadAsset,
  }) : _client = client ?? http.Client(),
       _loadAsset = loadAsset ?? _bundleBytes;

  static const repositoryRaw =
      'https://raw.githubusercontent.com/kemal-0/repfuel/main';
  static const catalogPath = 'food_dbs/index.json';

  static const bundled = [
    LibrarySource(
      id: 'starter',
      name: 'World starter foods',
      description: 'Everyday foods and dishes from around the world.',
      path: 'assets/food_dbs/starter.json.gz',
      bundled: true,
    ),
  ];

  final AppDatabase _source;
  final http.Client _client;
  final Future<List<int>> Function(String asset) _loadAsset;

  static Future<List<int>> _bundleBytes(String asset) async =>
      (await rootBundle.load(asset)).buffer.asUint8List();

  Future<List<LibrarySource>> catalog() async {
    try {
      final response = await _client
          .get(Uri.parse('$repositoryRaw/$catalogPath'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return bundled;
      final json = jsonDecode(response.body) as Map;
      final remote = [
        for (final entry in json['databases'] as List)
          LibrarySource.fromJson((entry as Map).cast<String, Object?>()),
      ];
      return mergeCatalog(bundled, remote);
    } catch (_) {
      return bundled;
    }
  }

  Future<FoodLibrary> load(LibrarySource source) async {
    if (source.bundled) {
      return FoodLibrary.decode(await _loadAsset(source.path));
    }
    final response = await _client
        .get(Uri.parse('$repositoryRaw/${source.path}'))
        .timeout(const Duration(seconds: 60));
    if (response.statusCode != 200) {
      throw Exception('Could not download ${source.name}.');
    }
    return FoodLibrary.decode(response.bodyBytes);
  }

  Future<Set<String>> existingKeys() async {
    final db = await _source.database;
    final rows = await db.query(
      'foods',
      columns: ['name'],
      where: 'parent_id IS NULL',
    );
    return {for (final row in rows) nameKey(row['name'] as String)};
  }

  Future<ImportResult> import(List<LibraryFood> foods) async {
    final db = await _source.database;
    final added = <int, LibraryFood>{};
    var skipped = 0;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'foods',
        columns: ['name'],
        where: 'parent_id IS NULL',
      );
      final known = {for (final row in rows) nameKey(row['name'] as String)};
      for (final food in foods) {
        if (!known.add(food.key)) {
          skipped++;
          continue;
        }
        int? parentId;
        for (final variant in food.variants) {
          final id = await txn.insert(
            'foods',
            _toFood(food, variant, parentId).toMap()..remove('id'),
          );
          parentId ??= id;
        }
        added[parentId!] = food;
      }
    });
    return ImportResult(added: added, skipped: skipped);
  }

  Food _toFood(LibraryFood food, LibraryVariant variant, int? parentId) => Food(
    name: food.name,
    caloriesPer100g: variant.calories,
    proteinPer100g: variant.protein,
    carbsPer100g: variant.carbs,
    fatPer100g: variant.fat,
    source: FoodSource.user,
    basis: food.basis,
    pieceSize: variant.pieceGrams,
    cupGrams: variant.cupGrams,
    micros: variant.micros.isEmpty ? null : variant.micros,
    category: food.category,
    parentId: parentId,
    variant: variant.label,
  );
}
