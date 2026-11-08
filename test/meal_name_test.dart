import 'package:custom_tracker/shared/meal_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ignores case and surrounding space', () {
    expect(mealKey(' Lunch '), mealKey('LUNCH'));
  });

  test('folds Turkish dotted and dotless i', () {
    expect(mealKey('KAHVALTI'), mealKey('kahvaltı'));
    expect(mealKey('İftar'), mealKey('iftar'));
  });

  test('keeps the first spelling', () {
    expect(uniqueMealNames(['Lunch', 'LUNCH', 'Dinner']), ['Lunch', 'Dinner']);
  });
}
