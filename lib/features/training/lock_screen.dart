import 'package:flutter/services.dart';

class WorkoutLock {
  static const _channel = MethodChannel('custom_tracker/lockscreen');

  static Future<void> set(bool visible) async {
    try {
      await _channel.invokeMethod<void>('setShowWhenLocked', visible);
    } catch (_) {}
  }
}
