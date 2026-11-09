import 'dart:async';

import 'package:custom_tracker/app/app.dart';
import 'package:custom_tracker/app/theme_controller.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/home_widgets.dart';
import 'package:custom_tracker/features/diary/meal_photo_capture.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.instance.load();
  await SettingsStore.instance.loadUnits();
  await FoodImages.init();
  unawaited(MealPhotoCapture.recover());
  final setupDone = await SettingsStore.instance.setupDone();
  unawaited(HomeWidgets.sync());
  runApp(App(setupDone: setupDone));
}
