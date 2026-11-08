import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsStore {
  SettingsStore._();

  static final SettingsStore instance = SettingsStore._();

  static const _kCalorieTarget = 'calorie_target';
  static const _kGoalWeight = 'goal_weight';
  static const _kProteinTarget = 'protein_target';
  static const _kApiKey = 'deepseek_api_key';

  static const _secure = FlutterSecureStorage();

  final ValueNotifier<int> revision = ValueNotifier(0);

  void _bump() => revision.value++;

  Future<int> calorieTarget() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_kCalorieTarget) ?? 2000;
  }

  Future<void> setCalorieTarget(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kCalorieTarget, value);
    _bump();
  }

  Future<int> proteinTarget() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_kProteinTarget) ?? 0;
  }

  Future<void> setProteinTarget(int value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value <= 0) {
      await prefs.remove(_kProteinTarget);
    } else {
      await prefs.setInt(_kProteinTarget, value);
    }
    _bump();
  }

  Future<double?> goalWeight() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_kGoalWeight);
  }

  Future<void> setGoalWeight(double? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove(_kGoalWeight);
    } else {
      await prefs.setDouble(_kGoalWeight, value);
    }
    _bump();
  }

  Future<String?> apiKey() => _secure.read(key: _kApiKey);


  Future<void> setApiKey(String? value) async {
    if (value == null || value.isEmpty) {
      await _secure.delete(key: _kApiKey);
      return;
    }
    await _secure.write(key: _kApiKey, value: value);
  }
}
