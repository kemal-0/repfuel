import 'dart:async';
import 'dart:convert';

import 'package:custom_tracker/shared/ai/ai_provider.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/net.dart';
import 'package:http/http.dart' as http;

class AiException implements Exception {
  AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AiImage {
  const AiImage({required this.bytes, required this.mimeType});
  final List<int> bytes;
  final String mimeType;
}

class AiClient {
  const AiClient();

  static const _timeout = Duration(seconds: 90);
  static const _maxTokens = 16000;

  Future<String> complete(
    String prompt, {
    AiImage? image,
    Map<String, Object?>? schema,
  }) async {
    final settings = SettingsStore.instance;
    final provider = await settings.aiProvider();
    final key = await settings.aiKey(provider);
    if (key == null || key.isEmpty) {
      throw AiException('Add your ${provider.label} API key in Profile first.');
    }
    final model = await settings.aiModel(provider);

    try {
      await ensureOnline(provider.host);
      return await switch (provider) {
        AiProvider.claude => _claude(prompt, key, model, image, schema),
        AiProvider.openai => _openai(prompt, key, model, image, schema),
      }.timeout(_timeout);
    } on AiException {
      rethrow;
    } on OfflineException {
      throw AiException('No internet connection.');
    } on TimeoutException {
      throw AiException('${provider.label} took too long. Try again.');
    } on FormatException {
      throw AiException('Unexpected response from ${provider.label}.');
    } on TypeError {
      throw AiException('Unexpected response from ${provider.label}.');
    } catch (_) {
      throw AiException(
        'Could not reach ${provider.label}. Check your connection.',
      );
    }
  }

  Future<String> _claude(
    String prompt,
    String key,
    String model,
    AiImage? image,
    Map<String, Object?>? schema,
  ) async {
    final response = await http.post(
      Uri.parse('https://api.anthropic.com/v1/messages'),
      headers: {
        'x-api-key': key,
        'anthropic-version': '2023-06-01',
        'anthropic-beta': 'server-side-fallback-2026-07-01',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': model,
        'max_tokens': _maxTokens,
        'fallbacks': 'default',
        'output_config': {
          'effort': 'medium',
          'format': ?_claudeFormat(schema),
        },
        'messages': [
          {
            'role': 'user',
            'content': [
              if (image != null)
                {
                  'type': 'image',
                  'source': {
                    'type': 'base64',
                    'media_type': image.mimeType,
                    'data': base64Encode(image.bytes),
                  },
                },
              {'type': 'text', 'text': prompt},
            ],
          },
        ],
      }),
    );
    _checkStatus(response);

    final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    if (body['stop_reason'] == 'refusal') {
      throw AiException('The request was declined by Claude.');
    }
    if (body['stop_reason'] == 'max_tokens') {
      throw AiException('The response was cut off. Try a shorter request.');
    }
    final text = (body['content'] as List)
        .whereType<Map>()
        .where((block) => block['type'] == 'text')
        .map((block) => block['text'] as String)
        .join();
    return _nonEmpty(text);
  }

  static Map<String, Object?>? _claudeFormat(Map<String, Object?>? schema) =>
      schema == null ? null : {'type': 'json_schema', 'schema': schema};

  Future<String> _openai(
    String prompt,
    String key,
    String model,
    AiImage? image,
    Map<String, Object?>? schema,
  ) async {
    final response = await http.post(
      Uri.parse('https://api.openai.com/v1/chat/completions'),
      headers: {
        'Authorization': 'Bearer $key',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': model,
        'max_completion_tokens': _maxTokens,
        if (schema != null)
          'response_format': {
            'type': 'json_schema',
            'json_schema': {
              'name': 'result',
              'strict': true,
              'schema': schema,
            },
          },
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': prompt},
              if (image != null)
                {
                  'type': 'image_url',
                  'image_url': {
                    'url':
                        'data:${image.mimeType};base64,'
                        '${base64Encode(image.bytes)}',
                  },
                },
            ],
          },
        ],
      }),
    );
    _checkStatus(response);

    final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    final choices = body['choices'] as List;
    if (choices.isEmpty) throw AiException('Empty response from OpenAI.');
    final message = (choices.first as Map)['message'] as Map;
    if (message['refusal'] != null) {
      throw AiException('The request was declined by OpenAI.');
    }
    return _nonEmpty(message['content'] as String? ?? '');
  }

  static void _checkStatus(http.Response response) {
    switch (response.statusCode) {
      case 200:
        return;
      case 401:
        throw AiException('Invalid API key. Check it in Profile.');
      case 404:
        throw AiException('Model not found. Check it in Profile.');
      case 429:
        throw AiException('Rate limited. Try again in a moment.');
      default:
        throw AiException('Request failed (${response.statusCode}).');
    }
  }

  static String _nonEmpty(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw AiException('Empty response.');
    return trimmed;
  }
}
