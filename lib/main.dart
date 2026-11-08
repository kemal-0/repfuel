import 'package:custom_tracker/app/app.dart';
import 'package:flutter/material.dart';
import 'package:openfoodfacts/openfoodfacts.dart';

void main() {
  OpenFoodAPIConfiguration.userAgent = UserAgent(
    name: 'CaloryTracker',
    url: 'https://github.com/your-account/custom_tracker',
  );
  OpenFoodAPIConfiguration.globalLanguages = [OpenFoodFactsLanguage.ENGLISH];
  runApp(const App());
}
