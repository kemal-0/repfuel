import 'dart:convert';

import 'package:http/http.dart' as http;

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

class DeepSeekException implements Exception {
  DeepSeekException(this.message);
  final String message;
  @override
  String toString() => message;
}

class DeepSeekApi {
  const DeepSeekApi();

  static const _endpoint = 'https://api.deepseek.com/chat/completions';
  static const _model = 'deepseek-v4-flash-vision-exp';
  static const _textModel = 'deepseek-v4-flash';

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

  static const _prompt = '''
You are a nutrition estimator. Identify every distinct food in the photo.
Turkish home cooking is common; use Turkish dish names when they apply.
Estimate the portion actually visible, in grams.
Respond ONLY with JSON in exactly this shape:
{"items":[{"name":"","grams":0,"calories_per_100g":0,"protein_per_100g":0,"carbs_per_100g":0,"fat_per_100g":0}]}
All nutrition values are per 100 grams, not per portion.
If the photo contains no food, return {"items":[]}.
''';

  static const _progressPrompt = '''
You are a strength and body-composition coach reading a block of training and
body data. Judge each of the three areas separately - lifting, bodyweight,
measurements - and say plainly whether each is progressing, stalling or
regressing, and which numbers say so. Pay attention to lifts that have not
moved in a long time, and to whether bodyweight direction matches the calorie
intake shown. Finish with one or two concrete actions.
If an area has too little data to judge, say that instead of guessing.
Be direct and quote the actual numbers. No preamble, no headings, no bullet
points, no disclaimers. Never mention that you are an AI.
''';

  Future<String> analyseProgress({
    required String summary,
    required String apiKey,
  }) => _chat('$_progressPrompt\n\n$summary', apiKey);

  Future<String> rateDay({
    required String summary,
    required String apiKey,
  }) => _chat('$_ratePrompt\n\n$summary', apiKey);

  Future<String> _chat(String prompt, String apiKey) async {
    final response = await http.post(
      Uri.parse(_endpoint),
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': _textModel,
        'messages': [
          {'role': 'user', 'content': prompt},
        ],
      }),
    );

    if (response.statusCode == 401) {
      throw DeepSeekException('Invalid API key. Check it in Profile.');
    }
    if (response.statusCode != 200) {
      throw DeepSeekException('Request failed (${response.statusCode}).');
    }

    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final choices = body['choices'] as List<Object?>?;
    if (choices == null || choices.isEmpty) {
      throw DeepSeekException('Empty response from DeepSeek.');
    }
    final content = ((choices.first as Map)['message'] as Map)['content'];
    if (content is! String || content.trim().isEmpty) {
      throw DeepSeekException('Unexpected response format.');
    }
    return content.trim();
  }

  Future<List<MealItem>> analyse({
    required List<int> imageBytes,
    required String mimeType,
    required String apiKey,
  }) async {
    final dataUrl = 'data:$mimeType;base64,${base64Encode(imageBytes)}';

    final response = await http.post(
      Uri.parse(_endpoint),
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': _model,
        'response_format': {'type': 'json_object'},
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': _prompt},
              {
                'type': 'image_url',
                'image_url': {'url': dataUrl, 'detail': 'original'},
              },
            ],
          },
        ],
      }),
    );

    if (response.statusCode == 401) {
      throw DeepSeekException('Invalid API key. Check it in Profile.');
    }
    if (response.statusCode != 200) {
      throw DeepSeekException('Request failed (${response.statusCode}).');
    }

    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final choices = body['choices'] as List<Object?>?;
    if (choices == null || choices.isEmpty) {
      throw DeepSeekException('Empty response from DeepSeek.');
    }
    final content = ((choices.first as Map)['message'] as Map)['content'];
    if (content is! String) {
      throw DeepSeekException('Unexpected response format.');
    }

    final parsed = jsonDecode(content);
    if (parsed is! Map || parsed['items'] is! List) {
      throw DeepSeekException('Could not read the estimate.');
    }
    return (parsed['items'] as List)
        .whereType<Map>()
        .map((item) => MealItem.fromJson(item.cast<String, Object?>()))
        .where((item) => item.caloriesPer100g > 0)
        .toList();
  }
}
