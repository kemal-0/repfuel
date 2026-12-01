import 'dart:convert';
import 'dart:io';

import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/food_category.dart';
import 'package:custom_tracker/shared/name_key.dart';

class LibraryVariant {
  const LibraryVariant({
    this.label,
    required this.calories,
    this.protein = 0,
    this.carbs = 0,
    this.fat = 0,
    this.pieceGrams,
    this.cupGrams,
    this.micros = const {},
    this.source = 'estimate',
  });

  factory LibraryVariant.fromJson(Map<String, Object?> json) => LibraryVariant(
    label: json['variant'] as String?,
    calories: _double(json['kcal']) ?? 0,
    protein: _double(json['protein']) ?? 0,
    carbs: _double(json['carbs']) ?? 0,
    fat: _double(json['fat']) ?? 0,
    pieceGrams: _double(json['piece_g']),
    cupGrams: _double(json['cup_g']),
    micros: {
      for (final entry in ((json['micros'] as Map?) ?? const {}).entries)
        if (entry.value is num)
          entry.key as String: (entry.value as num).toDouble(),
    },
    source: json['source'] as String? ?? 'estimate',
  );

  final String? label;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;
  final double? pieceGrams;
  final double? cupGrams;
  final Map<String, double> micros;
  final String source;

  bool get isUsda => source.startsWith('usda:');
}

class LibraryFood {
  const LibraryFood({
    required this.name,
    this.category,
    this.basis = FoodBasis.grams,
    this.cuisine = 'Global',
    required this.variants,
  });

  factory LibraryFood.fromJson(Map<String, Object?> json) {
    return LibraryFood(
      name: json['name'] as String,
      category: FoodCategory.parse(json['category']),
      basis: FoodBasis.parse(json['basis']),
      cuisine: json['cuisine'] as String? ?? 'Global',
      variants: [
        for (final variant in json['variants'] as List)
          LibraryVariant.fromJson((variant as Map).cast<String, Object?>()),
      ],
    );
  }

  final String name;
  final FoodCategory? category;
  final FoodBasis basis;
  final String cuisine;
  final List<LibraryVariant> variants;

  String get key => nameKey(name);

  LibraryVariant get main => variants.first;
}

class FoodLibrary {
  const FoodLibrary({
    required this.id,
    required this.name,
    this.version = 1,
    this.license = '',
    required this.foods,
  });

  factory FoodLibrary.fromJson(Map<String, Object?> json) => FoodLibrary(
    id: json['id'] as String,
    name: json['name'] as String,
    version: (json['version'] as num?)?.toInt() ?? 1,
    license: json['license'] as String? ?? '',
    foods: [
      for (final food in json['foods'] as List)
        if ((food as Map)['variants'] is List &&
            (food['variants'] as List).isNotEmpty)
          LibraryFood.fromJson(food.cast<String, Object?>()),
    ],
  );

  factory FoodLibrary.decode(List<int> bytes) {
    final plain = bytes.length > 1 && bytes[0] == 0x1f && bytes[1] == 0x8b
        ? gzip.decode(bytes)
        : bytes;
    return FoodLibrary.fromJson(
      (jsonDecode(utf8.decode(plain)) as Map).cast<String, Object?>(),
    );
  }

  final String id;
  final String name;
  final int version;
  final String license;
  final List<LibraryFood> foods;
}

class LibrarySource {
  const LibrarySource({
    required this.id,
    required this.name,
    this.description = '',
    this.version = 1,
    this.foodCount,
    required this.path,
    this.bundled = false,
  });

  factory LibrarySource.fromJson(Map<String, Object?> json) => LibrarySource(
    id: json['id'] as String,
    name: json['name'] as String,
    description: json['description'] as String? ?? '',
    version: (json['version'] as num?)?.toInt() ?? 1,
    foodCount: (json['foods'] as num?)?.toInt(),
    path: json['path'] as String,
  );

  final String id;
  final String name;
  final String description;
  final int version;
  final int? foodCount;
  final String path;
  final bool bundled;
}

List<LibrarySource> mergeCatalog(
  List<LibrarySource> bundled,
  List<LibrarySource> remote,
) {
  final merged = [...bundled];
  for (final source in remote) {
    final index = merged.indexWhere((known) => known.id == source.id);
    if (index < 0) {
      merged.add(source);
    } else if (source.version > merged[index].version) {
      merged[index] = source;
    }
  }
  return merged;
}

class LibrarySelection {
  LibrarySelection(this.foods, {Set<String> existing = const {}})
    : existing = {...existing};

  final List<LibraryFood> foods;
  final Set<String> existing;
  final Set<String> _selected = {};

  bool isExisting(LibraryFood food) => existing.contains(food.key);

  bool isSelected(LibraryFood food) => _selected.contains(food.key);

  int get count => _selected.length;

  List<LibraryFood> get chosen => [
    for (final food in foods)
      if (_selected.contains(food.key)) food,
  ];

  List<LibraryFood> visible({String query = '', FoodCategory? category}) {
    final needle = nameKey(query);
    return [
      for (final food in foods)
        if ((category == null || food.category == category) &&
            (needle.isEmpty ||
                food.key.contains(needle) ||
                nameKey(food.cuisine).contains(needle)))
          food,
    ];
  }

  void toggle(LibraryFood food) {
    if (isExisting(food)) return;
    if (!_selected.remove(food.key)) _selected.add(food.key);
  }

  void selectAll(Iterable<LibraryFood> foods) {
    for (final food in foods) {
      if (!isExisting(food)) _selected.add(food.key);
    }
  }

  void selectNone(Iterable<LibraryFood> foods) {
    for (final food in foods) {
      _selected.remove(food.key);
    }
  }

  void markImported(Iterable<LibraryFood> foods) {
    for (final food in foods) {
      _selected.remove(food.key);
      existing.add(food.key);
    }
  }
}

double? _double(Object? value) => value is num ? value.toDouble() : null;
