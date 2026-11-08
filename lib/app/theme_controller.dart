import 'dart:async';

import 'package:custom_tracker/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeMode {
  system('System'),
  light('Light'),
  dark('Dark'),
  scheduled('Schedule');

  const AppThemeMode(this.label);

  final String label;
}

bool isDarkAt(int minute, int from, int to) {
  if (from == to) return false;
  return from < to
      ? minute >= from && minute < to
      : minute >= from || minute < to;
}

class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();

  static const _kMode = 'theme_mode';
  static const _kPalette = 'theme_palette';
  static const _kDarkFrom = 'theme_dark_from';
  static const _kDarkTo = 'theme_dark_to';

  AppThemeMode _mode = AppThemeMode.system;
  AppPalette _palette = AppPalette.graphite;
  int _darkFrom = 20 * 60;
  int _darkTo = 7 * 60;
  Timer? _timer;

  AppThemeMode get mode => _mode;
  AppPalette get palette => _palette;
  TimeOfDay get darkFrom => _time(_darkFrom);
  TimeOfDay get darkTo => _time(_darkTo);

  ThemeMode get themeMode => switch (_mode) {
    AppThemeMode.system => ThemeMode.system,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.scheduled =>
      isDarkAt(_nowMinute(), _darkFrom, _darkTo)
          ? ThemeMode.dark
          : ThemeMode.light,
  };

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _mode = AppThemeMode.values.firstWhere(
      (mode) => mode.name == prefs.getString(_kMode),
      orElse: () => AppThemeMode.system,
    );
    _palette = AppPalette.values.firstWhere(
      (palette) => palette.name == prefs.getString(_kPalette),
      orElse: () => AppPalette.graphite,
    );
    _darkFrom = prefs.getInt(_kDarkFrom) ?? _darkFrom;
    _darkTo = prefs.getInt(_kDarkTo) ?? _darkTo;
    _arm();
  }

  Future<void> setMode(AppThemeMode mode) async {
    _mode = mode;
    _changed();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kMode, mode.name);
  }

  Future<void> setPalette(AppPalette palette) async {
    _palette = palette;
    _changed();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPalette, palette.name);
  }

  Future<void> setSchedule({TimeOfDay? from, TimeOfDay? to}) async {
    if (from != null) _darkFrom = from.hour * 60 + from.minute;
    if (to != null) _darkTo = to.hour * 60 + to.minute;
    _changed();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kDarkFrom, _darkFrom);
    await prefs.setInt(_kDarkTo, _darkTo);
  }

  void refresh() {
    if (_mode == AppThemeMode.scheduled) _changed();
  }

  void _changed() {
    _arm();
    notifyListeners();
  }

  void _arm() {
    _timer?.cancel();
    if (_mode != AppThemeMode.scheduled || _darkFrom == _darkTo) return;
    final now = DateTime.now();
    int minutesUntil(int target) => (target - _nowMinute() - 1) % 1440 + 1;
    final minutes = [
      minutesUntil(_darkFrom),
      minutesUntil(_darkTo),
    ].reduce((a, b) => a < b ? a : b);
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    ).add(Duration(minutes: minutes));
    _timer = Timer(next.difference(now), _changed);
  }

  static int _nowMinute() {
    final now = DateTime.now();
    return now.hour * 60 + now.minute;
  }

  static TimeOfDay _time(int minutes) =>
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
}
