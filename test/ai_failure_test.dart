import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:flutter_test/flutter_test.dart';

String _body(String message) => '{"error":{"message":"$message"}}';

void main() {
  test('a bad key never echoes the provider text', () {
    final message = aiFailureMessage('OpenAI', 401, _body('key sk-abc is bad'));
    expect(message, contains('API key'));
    expect(message, isNot(contains('sk-abc')));
  });

  test('reports an empty account', () {
    expect(
      aiFailureMessage('Claude', 400, _body('Your credit balance is too low')),
      'Your Claude account is out of credit.',
    );
    expect(
      aiFailureMessage('OpenAI', 429, _body('You exceeded your current quota')),
      'Your OpenAI account is out of credit.',
    );
  });

  test('passes on the provider reason for a rejected request', () {
    expect(
      aiFailureMessage('Claude', 400, _body('Image too small')),
      'Claude rejected the request. Image too small',
    );
  });

  test('names overload and server problems', () {
    expect(aiFailureMessage('Claude', 529, ''), contains('overloaded'));
    expect(aiFailureMessage('Claude', 503, 'x'), contains('(503)'));
  });

  test('survives a body that is not json', () {
    expect(
      aiFailureMessage('Claude', 418, '<html>'),
      'Claude returned an error (418).',
    );
  });
}
