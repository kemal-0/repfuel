import 'dart:async';

import 'package:custom_tracker/app/app.dart';
import 'package:custom_tracker/app/theme_controller.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/home_widgets.dart';
import 'package:flutter/material.dart';
import 'package:openfoodfacts/openfoodfacts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  OpenFoodAPIConfiguration.userAgent = UserAgent(
    name: 'PersonalTrainingTracker',
    url: 'https://github.com/your-account/custom_tracker',
  );
  OpenFoodAPIConfiguration.globalLanguages = [OpenFoodFactsLanguage.ENGLISH];
  await ThemeController.instance.load();
  await SettingsStore.instance.loadUnits();
  await FoodImages.init();
  final setupDone = await SettingsStore.instance.setupDone();
  unawaited(HomeWidgets.sync());
  runApp(App(setupDone: setupDone));
}
