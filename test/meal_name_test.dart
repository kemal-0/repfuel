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

  test('removes duplicates', () {
    expect(uniqueMealNames(['Lunch', 'LUNCH', 'dinner']).length, 2);
  });

  test('stores lowercase with single spaces', () {
    expect(
      normalizeMealName('  Post   WORKOUT ', turkish: false),
      'post workout',
    );
  });

  test('capitalizes each word', () {
    expect(displayMealName('post workout', turkish: false), 'Post Workout');
  });

  test('uses Turkish casing', () {
    expect(normalizeMealName('KAHVALTI', turkish: true), 'kahvaltı');
    expect(displayMealName('iftar', turkish: true), 'İftar');
    expect(displayMealName('ıspanak', turkish: true), 'Ispanak');
  });
}
