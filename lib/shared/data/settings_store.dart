import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/shared/ai/ai_provider.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool isSetupDone({
  required bool flagged,
  required bool hasTarget,
  required bool hasData,
}) => flagged || hasTarget || hasData;

class SettingsStore {
  SettingsStore._();

  static final SettingsStore instance = SettingsStore._();

  static const _kCalorieTarget = 'calorie_target';
  static const _kGoalWeight = 'goal_weight';
  static const _kProteinTarget = 'protein_target';
  static const _kGoalMode = 'goal_mode';
  static const _kGoalTolerance = 'goal_tolerance';
  static const _kGoalBelow = 'goal_below';
  static const _kGoalAbove = 'goal_above';
  static const _kVolumeTracking = 'volume_tracking';
  static const _kWeightUnit = 'weight_unit';
  static const _kLengthUnit = 'length_unit';
  static const _kFullScreenRestAlert = 'full_screen_rest_alert';
  static const _kAiProvider = 'ai_provider';
  static const _kSetupDone = 'setup_done';
  static const _kLegacyApiKey = 'deepseek_api_key';
  static const _kMealNames = 'meal_names';
  static const _kRestDayCalories = 'rest_day_calories';
  static const _kUnsplashKey = 'unsplash_access_key';

  static const _secure = FlutterSecureStorage();

  final ValueNotifier<int> revision = ValueNotifier(0);

  void _bump() => revision.value++;

  void notifyChanged() => _bump();

  Future<String?> workoutFinishedDay() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('workout_finished_day');
  }

  Future<void> setWorkoutFinishedDay(String day) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('workout_finished_day', day);
  }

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

  Future<GoalMode> goalMode() async {
    final prefs = await SharedPreferences.getInstance();
    return GoalMode.parse(prefs.getString(_kGoalMode));
  }

  Future<void> setGoalMode(GoalMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kGoalMode, mode.name);
    _bump();
  }

  Future<int> goalTolerance() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_kGoalTolerance) ?? 5;
  }

  Future<void> setGoalTolerance(int percent) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kGoalTolerance, percent.clamp(0, 50));
    _bump();
  }

  Future<(int, int)> goalRange() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      prefs.getInt(_kGoalBelow) ?? defaultGoalMargin,
      prefs.getInt(_kGoalAbove) ?? defaultGoalMargin,
    );
  }

  Future<void> setGoalRange(int below, int above) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kGoalBelow, below);
    await prefs.setInt(_kGoalAbove, above);
    _bump();
  }

  Future<void> loadUnits() async {
    final prefs = await SharedPreferences.getInstance();
    Units.weight = WeightUnit.values.firstWhere(
      (unit) => unit.name == prefs.getString(_kWeightUnit),
      orElse: () => WeightUnit.kg,
    );
    Units.length = LengthUnit.values.firstWhere(
      (unit) => unit.name == prefs.getString(_kLengthUnit),
      orElse: () => LengthUnit.cm,
    );
  }

  Future<void> setWeightUnit(WeightUnit unit) async {
    Units.weight = unit;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kWeightUnit, unit.name);
    _bump();
  }

  Future<void> setLengthUnit(LengthUnit unit) async {
    Units.length = unit;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLengthUnit, unit.name);
    _bump();
  }

  Future<bool> volumeTracking() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kVolumeTracking) ?? true;
  }

  Future<void> setVolumeTracking(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kVolumeTracking, value);
    _bump();
  }

  Future<bool> fullScreenRestAlert() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kFullScreenRestAlert) ?? false;
  }

  Future<void> setFullScreenRestAlert(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kFullScreenRestAlert, value);
    _bump();
  }

  Future<AiProvider> aiProvider() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_kAiProvider);
    return AiProvider.values.firstWhere(
      (provider) => provider.name == name,
      orElse: () => AiProvider.claude,
    );
  }

  Future<void> setAiProvider(AiProvider provider) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAiProvider, provider.name);
  }

  Future<String> aiModel(AiProvider provider) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('ai_model_${provider.name}') ??
        provider.defaultModel;
  }

  Future<void> setAiModel(AiProvider provider, String model) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'ai_model_${provider.name}';
    if (model.isEmpty || model == provider.defaultModel) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, model);
    }
  }

  Future<String> aiFastModel(AiProvider provider) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('ai_fast_model_${provider.name}') ??
        provider.defaultFastModel;
  }

  Future<void> setAiFastModel(AiProvider provider, String model) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'ai_fast_model_${provider.name}';
    if (model.isEmpty || model == provider.defaultFastModel) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, model);
    }
  }

  static const defaultMealNames = ['Breakfast', 'Lunch', 'Dinner', 'Snack'];

  Future<List<String>> mealNames() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_kMealNames) ?? defaultMealNames;
  }

  Future<void> setMealNames(List<String> names) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kMealNames, names);
    _bump();
  }

  Future<int?> restDayCalories() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_kRestDayCalories);
  }

  Future<void> setRestDayCalories(int? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null || value <= 0) {
      await prefs.remove(_kRestDayCalories);
    } else {
      await prefs.setInt(_kRestDayCalories, value);
    }
    _bump();
  }

  Future<String?> unsplashKey() => _secure.read(key: _kUnsplashKey);

  Future<void> setUnsplashKey(String value) async {
    if (value.trim().isEmpty) {
      await _secure.delete(key: _kUnsplashKey);
    } else {
      await _secure.write(key: _kUnsplashKey, value: value.trim());
    }
    _bump();
  }

  Future<bool> setupDone() async {
    final prefs = await SharedPreferences.getInstance();
    final flagged = prefs.getBool(_kSetupDone) ?? false;
    final hasTarget = prefs.containsKey(_kCalorieTarget);
    final hasData = !flagged && !hasTarget && await _hasAnyData();
    final done = isSetupDone(
      flagged: flagged,
      hasTarget: hasTarget,
      hasData: hasData,
    );
    if (done && !flagged) await prefs.setBool(_kSetupDone, true);
    return done;
  }

  Future<void> setSetupDone(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSetupDone, value);
  }

  Future<bool> _hasAnyData() async {
    final db = await AppDatabase.instance.database;
    for (final table in const ['entries', 'foods', 'set_logs']) {
      if ((await db.query(table, limit: 1)).isNotEmpty) return true;
    }
    return false;
  }

  Future<String?> aiKey(AiProvider provider) =>
      _secure.read(key: 'ai_key_${provider.name}');

  Future<void> setAiKey(AiProvider provider, String value) async {
    await _secure.delete(key: _kLegacyApiKey);
    final key = 'ai_key_${provider.name}';
    if (value.isEmpty) {
      await _secure.delete(key: key);
      return;
    }
    await _secure.write(key: key, value: value);
  }
}
