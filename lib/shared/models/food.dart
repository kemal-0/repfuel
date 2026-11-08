enum FoodSource {
  off,
  user;

  static FoodSource parse(Object? value) =>
      value == 'user' ? FoodSource.user : FoodSource.off;

  String get wire => name;

  String? get label => this == FoodSource.user ? 'Mine' : null;
}

class Food {
  const Food({
    this.id,
    required this.name,
    this.brand,
    this.barcode,
    this.imageUrl,
    required this.caloriesPer100g,
    this.proteinPer100g = 0,
    this.carbsPer100g = 0,
    this.fatPer100g = 0,
    this.source = FoodSource.off,
  });

  factory Food.fromMap(Map<String, Object?> map) => Food(
    id: map['id'] as int?,
    name: map['name'] as String,
    brand: map['brand'] as String?,
    barcode: map['barcode'] as String?,
    imageUrl: map['image_url'] as String?,
    caloriesPer100g: (map['calories_per_100g'] as num).toDouble(),
    proteinPer100g: (map['protein_per_100g'] as num?)?.toDouble() ?? 0,
    carbsPer100g: (map['carbs_per_100g'] as num?)?.toDouble() ?? 0,
    fatPer100g: (map['fat_per_100g'] as num?)?.toDouble() ?? 0,
    source: FoodSource.parse(map['source']),
  );

  final int? id;
  final String name;
  final String? brand;
  final String? barcode;
  final String? imageUrl;
  final double caloriesPer100g;
  final double proteinPer100g;
  final double carbsPer100g;
  final double fatPer100g;
  final FoodSource source;

  bool get isCustom => source == FoodSource.user;

  double caloriesFor(double grams) => caloriesPer100g * grams / 100.0;

  Food copyWith({int? id}) => Food(
    id: id ?? this.id,
    name: name,
    brand: brand,
    barcode: barcode,
    imageUrl: imageUrl,
    caloriesPer100g: caloriesPer100g,
    proteinPer100g: proteinPer100g,
    carbsPer100g: carbsPer100g,
    fatPer100g: fatPer100g,
    source: source,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'brand': brand,
    'barcode': barcode,
    'image_url': imageUrl,
    'calories_per_100g': caloriesPer100g,
    'protein_per_100g': proteinPer100g,
    'carbs_per_100g': carbsPer100g,
    'fat_per_100g': fatPer100g,
    'source': source.wire,
  };
}
