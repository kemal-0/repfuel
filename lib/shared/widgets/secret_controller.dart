import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

String maskSecret(String text) {
  if (text.length <= 8) return '•' * text.length;
  final shown = text.length >= 20 ? 6 : 3;
  return text.substring(0, shown) +
      '•' * (text.length - shown - 4) +
      text.substring(text.length - 4);
}

class SecretController extends TextEditingController {
  SecretController({super.text});

  bool revealed = false;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => revealed
      ? super.buildTextSpan(
          context: context,
          style: style,
          withComposing: withComposing,
        )
      : TextSpan(text: maskSecret(text), style: style);
}

Future<bool> confirmOwner(BuildContext context) async {
  final auth = LocalAuthentication();
  try {
    if (!await auth.isDeviceSupported()) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            const SnackBar(
              content: Text('Set a screen lock to view the full key.'),
            ),
          );
      }
      return false;
    }
    return await auth.authenticate(localizedReason: 'Show the full key');
  } catch (_) {
    return false;
  }
}
