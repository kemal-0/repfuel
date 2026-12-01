import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/meal_name.dart';
import 'package:custom_tracker/shared/models/food.dart';

enum EntryOrigin {
  ai('AI estimate'),
  preset('Preset');

  const EntryOrigin(this.label);

  final String label;

  static EntryOrigin? parse(Object? value) =>
      EntryOrigin.values.where((origin) => origin.name == value).firstOrNull;
}

class FoodEntry {
  const FoodEntry({
    this.id,
    this.foodId,
    this.meal,
    required this.grams,
    required this.loggedAt,
    required this.name,
    this.isCustom = false,
    this.isText = false,
    this.basis = FoodBasis.grams,
    required this.caloriesPer100g,
    this.proteinPer100g = 0,
    this.carbsPer100g = 0,
    this.fatPer100g = 0,
    this.micros,
    this.enteredAmount,
    this.enteredUnit,
    this.origin,
    this.originLabel,
  });

  factory FoodEntry.ofFood(
    Food food, {
    required double grams,
    required DateTime loggedAt,
    String? meal,
    double? enteredAmount,
    AmountUnit? enteredUnit,
    EntryOrigin? origin,
    String? originLabel,
  }) => FoodEntry(
    foodId: food.id,
    meal: meal,
    grams: grams,
    loggedAt: loggedAt,
    name: food.displayName,
    isCustom: food.isCustom,
    basis: food.basis,
    caloriesPer100g: food.caloriesPer100g,
    proteinPer100g: food.proteinPer100g,
    carbsPer100g: food.carbsPer100g,
    fatPer100g: food.fatPer100g,
    micros: food.micros,
    enteredAmount: enteredAmount,
    enteredUnit: enteredUnit,
    origin: origin,
    originLabel: originLabel,
  );

  factory FoodEntry.text({
    required String name,
    required double calories,
    double protein = 0,
    double carbs = 0,
    double fat = 0,
    required DateTime loggedAt,
    String? meal,
  }) => FoodEntry(
    meal: meal,
    grams: 100,
    loggedAt: loggedAt,
    name: name,
    isText: true,
    caloriesPer100g: calories,
    proteinPer100g: protein,
    carbsPer100g: carbs,
    fatPer100g: fat,
  );

  final int? id;
  final int? foodId;
  final String? meal;
  final double grams;
  final DateTime loggedAt;
  final String name;
  final bool isCustom;
  final bool isText;
  final FoodBasis basis;
  final double caloriesPer100g;
  final double proteinPer100g;
  final double carbsPer100g;
  final double fatPer100g;
  final Map<String, double>? micros;
  final double? enteredAmount;
  final AmountUnit? enteredUnit;
  final EntryOrigin? origin;
  final String? originLabel;

  static String dayKeyFor(DateTime date) => dayKey(date);

  Map<String, Object?> toMap() => {
    'food_id': foodId,
    'meal': meal == null ? null : normalizeMealName(meal!),
    'grams': grams,
    'logged_at': loggedAt.millisecondsSinceEpoch,
    'day': dayKey(loggedAt),
    'name': name,
    'is_custom': isCustom ? 1 : 0,
    'is_text': isText ? 1 : 0,
    'basis': basis.wire,
    'calories_per_100g': caloriesPer100g,
    'protein_per_100g': proteinPer100g,
    'carbs_per_100g': carbsPer100g,
    'fat_per_100g': fatPer100g,
    'micros': encodeMicros(micros),
    'entered_amount': enteredAmount,
    'entered_unit': enteredUnit?.name,
    'origin': origin?.name,
    'origin_label': originLabel,
  };
}
