import 'package:custom_tracker/app/app.dart';
import 'package:custom_tracker/app/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:openfoodfacts/openfoodfacts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  OpenFoodAPIConfiguration.userAgent = UserAgent(
    name: 'CaloryTracker',
    url: 'https://github.com/your-account/custom_tracker',
  );
  OpenFoodAPIConfiguration.globalLanguages = [OpenFoodFactsLanguage.ENGLISH];
  await ThemeController.instance.load();
  runApp(const App());
}
