import 'dart:convert';

import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/food_category.dart';

enum FoodSource {
  off,
  user;

  static FoodSource parse(Object? value) =>
      value == 'user' ? FoodSource.user : FoodSource.off;

  String get wire => name;

}

Map<String, double>? decodeMicros(Object? value) {
  if (value is! String || value.isEmpty) return null;
  final decoded = jsonDecode(value);
  if (decoded is! Map) return null;
  return {
    for (final entry in decoded.entries)
      if (entry.value is num)
        entry.key as String: (entry.value as num).toDouble(),
  };
}

String? encodeMicros(Map<String, double>? micros) =>
    micros == null || micros.isEmpty ? null : jsonEncode(micros);

class Food {
  const Food({
    this.id,
    required this.name,
    this.barcode,
    this.imageUrl,
    this.imagePath,
    required this.caloriesPer100g,
    this.proteinPer100g = 0,
    this.carbsPer100g = 0,
    this.fatPer100g = 0,
    this.source = FoodSource.off,
    this.basis = FoodBasis.grams,
    this.pieceSize,
    this.micros,
    this.category,
    this.cupGrams,
    this.parentId,
    this.variant,
  });

  factory Food.fromMap(Map<String, Object?> map) => Food(
    id: map['id'] as int?,
    name: map['name'] as String,
    barcode: map['barcode'] as String?,
    imageUrl: map['image_url'] as String?,
    imagePath: map['image_path'] as String?,
    caloriesPer100g: (map['calories_per_100g'] as num).toDouble(),
    proteinPer100g: (map['protein_per_100g'] as num?)?.toDouble() ?? 0,
    carbsPer100g: (map['carbs_per_100g'] as num?)?.toDouble() ?? 0,
    fatPer100g: (map['fat_per_100g'] as num?)?.toDouble() ?? 0,
    source: FoodSource.parse(map['source']),
    basis: FoodBasis.parse(map['basis']),
    pieceSize: (map['piece_grams'] as num?)?.toDouble(),
    micros: decodeMicros(map['micros']),
    category: FoodCategory.parse(map['category']),
    cupGrams: (map['cup_grams'] as num?)?.toDouble(),
    parentId: map['parent_id'] as int?,
    variant: map['variant'] as String?,
  );

  final int? id;
  final String name;
  final String? barcode;
  final String? imageUrl;
  final String? imagePath;
  final double caloriesPer100g;
  final double proteinPer100g;
  final double carbsPer100g;
  final double fatPer100g;
  final FoodSource source;
  final FoodBasis basis;
  final double? pieceSize;
  final Map<String, double>? micros;
  final FoodCategory? category;
  final double? cupGrams;
  final int? parentId;
  final String? variant;

  String get displayName {
    final label = variant?.trim();
    return label == null || label.isEmpty ? name : '$name ($label)';
  }

  bool get isCustom => source == FoodSource.user;

  Per100 get per100 => Per100(
    calories: caloriesPer100g,
    protein: proteinPer100g,
    carbs: carbsPer100g,
    fat: fatPer100g,
  );

  double caloriesFor(double grams) => caloriesPer100g * grams / 100.0;

  Food copyWith({
    int? id,
    String? name,
    String? imagePath,
    double? pieceSize,
    FoodCategory? category,
    double? cupGrams,
    int? parentId,
    String? variant,
    Per100? per100,
    Map<String, double>? micros,
  }) => Food(
    id: id ?? this.id,
    name: name ?? this.name,
    barcode: barcode,
    imageUrl: imageUrl,
    imagePath: imagePath ?? this.imagePath,
    caloriesPer100g: per100?.calories ?? caloriesPer100g,
    proteinPer100g: per100?.protein ?? proteinPer100g,
    carbsPer100g: per100?.carbs ?? carbsPer100g,
    fatPer100g: per100?.fat ?? fatPer100g,
    source: source,
    basis: basis,
    pieceSize: pieceSize ?? this.pieceSize,
    micros: micros ?? this.micros,
    category: category ?? this.category,
    cupGrams: cupGrams ?? this.cupGrams,
    parentId: parentId ?? this.parentId,
    variant: variant ?? this.variant,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'barcode': barcode,
    'image_url': imageUrl,
    'image_path': imagePath,
    'calories_per_100g': caloriesPer100g,
    'protein_per_100g': proteinPer100g,
    'carbs_per_100g': carbsPer100g,
    'fat_per_100g': fatPer100g,
    'source': source.wire,
    'basis': basis.wire,
    'piece_grams': pieceSize,
    'micros': encodeMicros(micros),
    'category': category?.name,
    'cup_grams': cupGrams,
    'parent_id': parentId,
    'variant': variant,
  };
}
