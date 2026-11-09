import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

class RestNotifications {
  RestNotifications._();

  static final RestNotifications instance = RestNotifications._();

  static const _id = 4101;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _asked = false;

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<bool> _init() async {
    if (!_supported) return false;
    if (_ready) return true;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_rest'),
        ),
      );
      _ready = true;
    } catch (_) {
      return false;
    }
    return true;
  }

  Future<bool> _permitted() async {
    final android = _android;
    if (android == null) return false;
    if (await android.areNotificationsEnabled() ?? false) return true;
    if (_asked) return false;
    _asked = true;
    return await android.requestNotificationsPermission() ?? false;
  }

  Future<void> allowFullScreen() async {
    try {
      if (!await _init() || !await _permitted()) return;
      final android = _android;
      if (android == null) return;
      if (!(await android.canScheduleExactNotifications() ?? false)) {
        await android.requestExactAlarmsPermission();
      }
      await android.requestFullScreenIntentPermission();
    } catch (_) {}
  }

  Future<bool> schedule(DateTime at, {required bool fullScreen}) async {
    try {
      if (!await _init() || !await _permitted()) return false;
      await _plugin.cancel(id: _id);
      if (!at.isAfter(DateTime.now())) return false;

      final exact = await _android?.canScheduleExactNotifications() ?? false;
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          fullScreen ? 'rest_alarm' : 'rest_timer',
          fullScreen ? 'Rest alert' : 'Rest timer',
          channelDescription: 'Tells you when your rest is over',
          importance: fullScreen ? Importance.max : Importance.high,
          priority: Priority.high,
          category: fullScreen ? AndroidNotificationCategory.alarm : null,
          fullScreenIntent: fullScreen,
          autoCancel: true,
        ),
      );
      final when = tz.TZDateTime.fromMillisecondsSinceEpoch(
        tz.UTC,
        at.millisecondsSinceEpoch,
      );

      Future<void> post(AndroidScheduleMode mode) => _plugin.zonedSchedule(
        id: _id,
        title: 'Rest over',
        body: 'Time for your next set',
        scheduledDate: when,
        notificationDetails: details,
        androidScheduleMode: mode,
      );

      try {
        await post(
          exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } catch (_) {
        await post(AndroidScheduleMode.inexactAllowWhileIdle);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancel() async {
    try {
      if (!await _init()) return;
      await _plugin.cancel(id: _id);
    } catch (_) {}
  }
}
