import 'dart:ui';

import 'package:custom_tracker/shared/name_key.dart';

bool get _deviceTurkish =>
    PlatformDispatcher.instance.locale.languageCode == 'tr';

String mealKey(String name) => nameKey(name);

String normalizeMealName(String name, {bool? turkish}) => name
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll('İ', 'i')
    .replaceAll('I', (turkish ?? _deviceTurkish) ? 'ı' : 'i')
    .toLowerCase();

String displayMealName(String name, {bool? turkish}) {
  final tr = turkish ?? _deviceTurkish;
  return normalizeMealName(name, turkish: tr)
      .split(' ')
      .map((word) {
        if (word.isEmpty) return word;
        final first = word[0] == 'i' && tr ? 'İ' : word[0].toUpperCase();
        return first + word.substring(1);
      })
      .join(' ');
}

List<String> uniqueMealNames(Iterable<String> names) {
  final seen = <String>{};
  return [
    for (final name in names)
      if (seen.add(mealKey(name))) displayMealName(name),
  ];
}
