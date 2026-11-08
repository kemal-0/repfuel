import 'package:custom_tracker/app/theme_controller.dart';
import 'package:custom_tracker/shared/widgets/chart_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nice scale snaps to round steps', () {
    final scale = niceScale(71.3, 78.9);
    expect(scale.step, 5);
    expect(scale.min, 70);
    expect(scale.max, 80);
  });

  test('nice scale handles a flat series', () {
    final scale = niceScale(80, 80);
    expect(scale.max, greaterThanOrEqualTo(scale.min));
    expect(scale.step, greaterThan(0));
  });

  test('schedule wraps past midnight', () {
    expect(isDarkAt(21 * 60, 20 * 60, 7 * 60), isTrue);
    expect(isDarkAt(6 * 60, 20 * 60, 7 * 60), isTrue);
    expect(isDarkAt(12 * 60, 20 * 60, 7 * 60), isFalse);
  });
}
