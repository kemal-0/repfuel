import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MealPhotoCapture {
  const MealPhotoCapture._();

  static const _pending = 'pending_meal_photo';
  static final _repository = DiaryRepository(AppDatabase.instance);

  static Future<bool> take(DateTime day, String meal) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pending, '${dayKey(day)}|$meal');
    final XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        imageQuality: 85,
      );
    } finally {
      await prefs.remove(_pending);
    }
    if (picked == null) return false;
    await _repository.addMealPhoto(day, meal, await picked.readAsBytes());
    return true;
  }

  static Future<void> recover() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.getString(_pending);
      if (pending == null) return;
      final lost = await ImagePicker().retrieveLostData();
      await prefs.remove(_pending);
      final file = lost.file;
      if (file == null) return;
      final split = pending.indexOf('|');
      await _repository.addMealPhoto(
        DateTime.parse(pending.substring(0, split)),
        pending.substring(split + 1),
        await file.readAsBytes(),
      );
      SettingsStore.instance.notifyChanged();
    } catch (_) {}
  }
}
