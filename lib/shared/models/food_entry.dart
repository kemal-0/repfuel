import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/meal_name.dart';

class FoodEntry {
  const FoodEntry({
    this.id,
    this.foodId,
    this.meal,
    required this.grams,
    required this.loggedAt,
    this.adHocName,
    this.adHocCaloriesPer100g,
    this.adHocProteinPer100g,
    this.adHocCarbsPer100g,
    this.adHocFatPer100g,
  });

  factory FoodEntry.food({
    required int foodId,
    required double grams,
    required DateTime loggedAt,
    String? meal,
  }) =>
      FoodEntry(
        foodId: foodId,
        grams: grams,
        loggedAt: loggedAt,
        meal: meal,
      );

  factory FoodEntry.adHoc({
    required String name,
    required double grams,
    required DateTime loggedAt,
    required double caloriesPer100g,
    double proteinPer100g = 0,
    double carbsPer100g = 0,
    double fatPer100g = 0,
    String? meal,
  }) =>
      FoodEntry(
        grams: grams,
        loggedAt: loggedAt,
        meal: meal,
        adHocName: name,
        adHocCaloriesPer100g: caloriesPer100g,
        adHocProteinPer100g: proteinPer100g,
        adHocCarbsPer100g: carbsPer100g,
        adHocFatPer100g: fatPer100g,
      );

  final int? id;
  final int? foodId;
  final String? meal;
  final double grams;
  final DateTime loggedAt;
  final String? adHocName;
  final double? adHocCaloriesPer100g;
  final double? adHocProteinPer100g;
  final double? adHocCarbsPer100g;
  final double? adHocFatPer100g;

  static String dayKeyFor(DateTime date) => dayKey(date);

  Map<String, Object?> toMap() => {
        'food_id': foodId,
        'meal': meal == null ? null : normalizeMealName(meal!),
        'grams': grams,
        'logged_at': loggedAt.millisecondsSinceEpoch,
        'day': dayKey(loggedAt),
        'ad_hoc_name': adHocName,
        'ad_hoc_calories_per_100g': adHocCaloriesPer100g,
        'ad_hoc_protein_per_100g': adHocProteinPer100g,
        'ad_hoc_carbs_per_100g': adHocCarbsPer100g,
        'ad_hoc_fat_per_100g': adHocFatPer100g,
      };
}
