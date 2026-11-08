import 'package:custom_tracker/features/training/data/training_types.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    Units.weight = WeightUnit.kg;
    Units.length = LengthUnit.cm;
  });

  test('converts pounds and back', () {
    Units.weight = WeightUnit.lb;
    expect(Units.fromKg(100), closeTo(220.46, 0.01));
    expect(Units.toKg(Units.fromKg(82.5)), closeTo(82.5, 1e-9));
  });

  test('converts inches and back', () {
    Units.length = LengthUnit.inch;
    expect(Units.fromCm(2.54), closeTo(1, 1e-9));
    expect(Units.toCm(Units.fromCm(91)), closeTo(91, 1e-9));
  });

  test('weighted labels follow the unit, others do not', () {
    Units.weight = WeightUnit.lb;
    expect(ExerciseKind.weighted.chartUnit, 'lb');
    expect(ExerciseKind.bodyweight.chartUnit, 'reps');
    expect(formatVolume(ExerciseKind.weighted, 1000), '2,205 lb');
    expect(ExerciseKind.bodyweight.display(10), 10);
  });
}
