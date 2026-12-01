import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:custom_tracker/shared/ai/ai_provider.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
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

bool isTransientStatus(int status) =>
    status == 408 || status == 429 || status == 529 || status >= 500;

class AiCancelled extends AiException {
  AiCancelled() : super('Cancelled.');
}

class _StatusFailure implements Exception {
  _StatusFailure(this.status, this.body);
  final int status;
  final String body;
}

class AiImage {
  const AiImage({required this.bytes, required this.mimeType});
  final List<int> bytes;
  final String mimeType;
}

class AiClient {
  const AiClient();

  static const timeout = Duration(seconds: 90);
  static const attempts = 3;
  static final status = ValueNotifier<String?>(null);
  static http.Client? _active;
  static bool _cancelled = false;

  static void cancel() {
    final client = _active;
    if (client == null) return;
    _cancelled = true;
    client.close();
  }

  static const _maxTokens = 16000;

  Future<String> complete(
    String prompt, {
    String? system,
    List<AiImage> images = const [],
    Map<String, Object?>? schema,
    bool fast = false,
  }) async {
    final settings = SettingsStore.instance;
    final provider = await settings.aiProvider();
    final key = await settings.aiKey(provider);
    if (key == null || key.isEmpty) {
      throw AiException('Add your ${provider.label} API key in Profile first.');
    }
    final model = fast
        ? await settings.aiFastModel(provider)
        : await settings.aiModel(provider);
    final request = _Request(
      prompt: prompt,
      system: system,
      key: key,
      model: model,
      images: images,
      schema: schema,
      fast: fast,
    );

    _cancelled = false;
    Object? lastError;
    try {
      for (var attempt = 1; attempt <= attempts; attempt++) {
        if (_cancelled) throw AiCancelled();
        final client = http.Client();
        _active = client;
        status.value = attempt == 1
            ? 'Waiting for ${provider.label}'
            : 'Retrying (attempt $attempt of $attempts)';
        try {
          return await switch (provider) {
            AiProvider.claude => _claude(client, request),
            AiProvider.openai => _openai(client, request),
          }.timeout(timeout);
        } on AiException {
          rethrow;
        } on _StatusFailure catch (failure) {
          lastError = failure;
          if (!isTransientStatus(failure.status) || attempt == attempts) break;
        } on SocketException catch (error) {
          lastError = error;
        } on http.ClientException catch (error) {
          lastError = error;
        } on HandshakeException catch (error) {
          lastError = error;
        } on TimeoutException catch (error) {
          lastError = error;
          break;
        } catch (error) {
          lastError = error;
          break;
        } finally {
          client.close();
        }
        if (_cancelled) throw AiCancelled();
        if (attempt < attempts) {
          status.value = 'Connection hiccup, trying again';
          await Future<void>.delayed(Duration(seconds: attempt * 2));
        }
      }
      throw _failure(lastError, provider);
    } finally {
      status.value = null;
      _active = null;
    }
  }

  static AiException _failure(Object? error, AiProvider provider) {
    if (_cancelled) return AiCancelled();
    final label = provider.label;
    return AiException(switch (error) {
      _StatusFailure(:final status, :final body) => aiFailureMessage(
        label,
        status,
        body,
      ),
      TimeoutException() =>
        '$label did not answer within ${timeout.inSeconds} seconds. '
            'Try again.',
      FormatException() ||
      TypeError() => '$label sent a response the app could not read.',
      HandshakeException() =>
        'Secure connection to $label failed. '
            'Check the phone date and any VPN.',
      SocketException() || http.ClientException() =>
        'Could not reach $label after $attempts tries. '
            'The connection looks unstable.',
      _ => 'Could not reach $label. Check your connection.',
    });
  }

  Future<String> _claude(http.Client client, _Request request) async {
    final response = await client.post(
      Uri.parse('https://api.anthropic.com/v1/messages'),
      headers: {
        'x-api-key': request.key,
        'anthropic-version': '2023-06-01',
        'anthropic-beta': 'server-side-fallback-2026-07-01',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': request.model,
        'max_tokens': _maxTokens,
        'fallbacks': 'default',
        'system': ?request.system,
        'output_config': {
          'effort': request.fast ? 'low' : 'medium',
          'format': ?_claudeFormat(request.schema),
        },
        'messages': [
          {
            'role': 'user',
            'content': [
              for (final image in request.images)
                {
                  'type': 'image',
                  'source': {
                    'type': 'base64',
                    'media_type': image.mimeType,
                    'data': base64Encode(image.bytes),
                  },
                },
              {'type': 'text', 'text': request.prompt},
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

  Future<String> _openai(http.Client client, _Request request) async {
    final response = await client.post(
      Uri.parse('https://api.openai.com/v1/chat/completions'),
      headers: {
        'Authorization': 'Bearer ${request.key}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': request.model,
        'max_completion_tokens': _maxTokens,
        if (request.schema != null)
          'response_format': {
            'type': 'json_schema',
            'json_schema': {
              'name': 'result',
              'strict': true,
              'schema': request.schema,
            },
          },
        'messages': [
          if (request.system != null)
            {'role': 'system', 'content': request.system},
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': request.prompt},
              for (final image in request.images)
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
    status.value = 'Reading the response';
    if (response.statusCode == 200) return;
    throw _StatusFailure(
      response.statusCode,
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
  }

  static String _nonEmpty(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw AiException('Empty response.');
    return trimmed;
  }
}

class _Request {
  const _Request({
    required this.prompt,
    required this.system,
    required this.key,
    required this.model,
    required this.images,
    required this.schema,
    required this.fast,
  });

  final String prompt;
  final String? system;
  final String key;
  final String model;
  final List<AiImage> images;
  final Map<String, Object?>? schema;
  final bool fast;
}

enum KeyCheck { valid, invalid, unreachable }

typedef KeyChecker = Future<KeyCheck> Function(AiProvider provider, String key);

class AiKeys {
  static KeyChecker check = _check;

  static Future<KeyCheck> _check(AiProvider provider, String key) async {
    final client = http.Client();
    try {
      final response = await switch (provider) {
        AiProvider.claude => client.get(
          Uri.parse('https://api.anthropic.com/v1/models?limit=1'),
          headers: {'x-api-key': key, 'anthropic-version': '2023-06-01'},
        ),
        AiProvider.openai => client.get(
          Uri.parse('https://api.openai.com/v1/models'),
          headers: {'Authorization': 'Bearer $key'},
        ),
      }.timeout(const Duration(seconds: 20));
      return switch (response.statusCode) {
        200 || 429 => KeyCheck.valid,
        401 || 403 => KeyCheck.invalid,
        _ => KeyCheck.unreachable,
      };
    } catch (_) {
      return KeyCheck.unreachable;
    } finally {
      client.close();
    }
  }

  static String? problem(KeyCheck result, AiProvider provider) =>
      switch (result) {
        KeyCheck.valid => null,
        KeyCheck.invalid =>
          '${provider.label} rejected this key. Check that it is copied '
              'in full.',
        KeyCheck.unreachable =>
          'Could not reach ${provider.label} to check the key. '
              'Check your connection and try again.',
      };
}
