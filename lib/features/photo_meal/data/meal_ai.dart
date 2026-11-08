import 'dart:convert';

import 'package:custom_tracker/shared/ai/ai_client.dart';

class MealItem {
  MealItem({
    required this.name,
    required this.grams,
    required this.caloriesPer100g,
    required this.proteinPer100g,
    required this.carbsPer100g,
    required this.fatPer100g,
  });

  factory MealItem.fromJson(Map<String, Object?> json) => MealItem(
        name: (json['name'] as String?)?.trim() ?? 'Unknown',
        grams: _num(json['grams']) ?? 100,
        caloriesPer100g: _num(json['calories_per_100g']) ?? 0,
        proteinPer100g: _num(json['protein_per_100g']) ?? 0,
        carbsPer100g: _num(json['carbs_per_100g']) ?? 0,
        fatPer100g: _num(json['fat_per_100g']) ?? 0,
      );

  String name;
  double grams;
  double caloriesPer100g;
  double proteinPer100g;
  double carbsPer100g;
  double fatPer100g;

  double get calories => caloriesPer100g * grams / 100.0;

  static double? _num(Object? value) => switch (value) {
        num n => n.toDouble(),
        String s => double.tryParse(s),
        _ => null,
      };
}

class MealAi {
  const MealAi();

  static const _client = AiClient();

  static const _ratePrompt = '''
You are a pragmatic nutrition coach. You are given one day of food logging.
Give a short assessment: two or three sentences on how the day looks
(calories against the target, protein, balance), then one or two concrete
suggestions for the rest of the day or tomorrow.
Be direct and specific about the actual foods listed. No preamble, no
headings, no bullet points, no disclaimers. Never mention that you are an AI.
If the data looks obviously wrong (an impossible calorie count), say so
plainly instead of pretending it is real.
''';

  static const _photoPrompt = '''
You are a nutrition estimator. Identify every distinct food in the photo.
Turkish home cooking is common; use Turkish dish names when they apply.
Estimate the portion actually visible, in grams.
All nutrition values are per 100 grams, not per portion.
If the photo contains no food, return an empty items list.
''';

  static const Map<String, Object?> _itemsSchema = {
    'type': 'object',
    'additionalProperties': false,
    'required': ['items'],
    'properties': {
      'items': {
        'type': 'array',
        'items': {
          'type': 'object',
          'additionalProperties': false,
          'required': [
            'name',
            'grams',
            'calories_per_100g',
            'protein_per_100g',
            'carbs_per_100g',
            'fat_per_100g',
          ],
          'properties': {
            'name': {'type': 'string'},
            'grams': {'type': 'number'},
            'calories_per_100g': {'type': 'number'},
            'protein_per_100g': {'type': 'number'},
            'carbs_per_100g': {'type': 'number'},
            'fat_per_100g': {'type': 'number'},
          },
        },
      },
    },
  };

  Future<String> rateDay({required String summary}) =>
      _client.complete('$_ratePrompt\n\n$summary');

  Future<List<MealItem>> analyse({
    required List<int> imageBytes,
    required String mimeType,
  }) async {
    final content = await _client.complete(
      _photoPrompt,
      image: AiImage(bytes: imageBytes, mimeType: mimeType),
      schema: _itemsSchema,
    );

    final Object? parsed;
    try {
      parsed = jsonDecode(content);
    } on FormatException {
      throw AiException('Could not read the estimate.');
    }
    if (parsed is! Map || parsed['items'] is! List) {
      throw AiException('Could not read the estimate.');
    }
    return (parsed['items'] as List)
        .whereType<Map>()
        .map((item) => MealItem.fromJson(item.cast<String, Object?>()))
        .where((item) => item.caloriesPer100g > 0)
        .toList();
  }
}
