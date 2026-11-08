import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:custom_tracker/shared/ai/ai_provider.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/net.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class AiException implements Exception {
  AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

String aiFailureMessage(String provider, int status, String body) {
  var detail = '';
  try {
    final error = (jsonDecode(body) as Map)['error'] as Map;
    detail = (error['message'] as String).trim();
  } catch (_) {}
  if (detail.length > 160) detail = '${detail.substring(0, 160)}…';
  final lower = detail.toLowerCase();
  if (status != 401 && (lower.contains('credit') || lower.contains('quota'))) {
    return 'Your $provider account is out of credit.';
  }
  String withDetail(String text) => detail.isEmpty ? text : '$text $detail';
  return switch (status) {
    400 => withDetail('$provider rejected the request.'),
    401 => '$provider rejected the API key. Check it in Profile.',
    403 => withDetail('This API key is not allowed to do that.'),
    404 => 'Model not found. Check the model name in Profile.',
    408 || 504 => '$provider timed out. Try again.',
    413 => 'The request is too large. Try a smaller photo or less text.',
    429 => 'Too many requests. Wait a moment and try again.',
    529 => '$provider is overloaded right now. Try again shortly.',
    >= 500 => '$provider is having a problem ($status). Try again shortly.',
    _ => withDetail('$provider returned an error ($status).'),
  };
}

class AiImage {
  const AiImage({required this.bytes, required this.mimeType});
  final List<int> bytes;
  final String mimeType;
}

class AiClient {
  const AiClient();

  static const timeout = Duration(seconds: 90);
  static final status = ValueNotifier<String?>(null);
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
      status.value = 'Checking connection';
      await ensureOnline(provider.host);
      status.value = 'Waiting for ${provider.label}';
      return await switch (provider) {
        AiProvider.claude => _claude(prompt, key, model, image, schema),
        AiProvider.openai => _openai(prompt, key, model, image, schema),
      }.timeout(timeout);
    } on AiException {
      rethrow;
    } on OfflineException {
      throw AiException('No internet connection.');
    } on TimeoutException {
      throw AiException(
        '${provider.label} did not answer within ${timeout.inSeconds} seconds. '
        'Try again.',
      );
    } on FormatException {
      throw AiException('${provider.label} sent a response the app could not read.');
    } on TypeError {
      throw AiException('${provider.label} sent a response the app could not read.');
    } on HandshakeException {
      throw AiException(
        'Secure connection to ${provider.label} failed. '
        'Check the phone date and any VPN.',
      );
    } on SocketException {
      throw AiException('The connection to ${provider.label} was lost.');
    } catch (_) {
      throw AiException(
        'Could not reach ${provider.label}. Check your connection.',
      );
    } finally {
      status.value = null;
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
    _checkStatus(response, AiProvider.claude.label);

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
    _checkStatus(response, AiProvider.openai.label);

    final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    final choices = body['choices'] as List;
    if (choices.isEmpty) throw AiException('Empty response from OpenAI.');
    final message = (choices.first as Map)['message'] as Map;
    if (message['refusal'] != null) {
      throw AiException('The request was declined by OpenAI.');
    }
    return _nonEmpty(message['content'] as String? ?? '');
  }

  static void _checkStatus(http.Response response, String provider) {
    status.value = 'Reading the response';
    if (response.statusCode == 200) return;
    throw AiException(
      aiFailureMessage(
        provider,
        response.statusCode,
        utf8.decode(response.bodyBytes, allowMalformed: true),
      ),
    );
  }

  static String _nonEmpty(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw AiException('Empty response.');
    return trimmed;
  }
}
