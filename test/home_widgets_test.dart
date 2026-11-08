import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/shared/home_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Exercise _exercise(int i) => Exercise(
  id: i,
  defId: i,
  dayId: 1,
  name: 'Lift $i',
  kind: ExerciseKind.weighted,
  sets: 3,
  target: const TargetRange(8, 12),
  rest: null,
  position: i,
);

ProgramDay _day(String name, int count) => ProgramDay(
  id: 1,
  weekday: 1,
  name: name,
  exercises: [for (var i = 0; i < count; i++) _exercise(i)],
);

void main() {
  group('workoutWidgetText', () {
    test('rest day', () {
      final text = workoutWidgetText(_day('', 0), 1);
      expect(text.title, 'Monday');
      expect(text.body, 'Rest day');
      expect(workoutWidgetText(null, 3).body, 'Rest day');
    });

    test('lists exercises with targets', () {
      final text = workoutWidgetText(_day('Push', 2), 1);
      expect(text.title, 'Push');
      expect(text.body, 'Lift 0  3 x 8–12\nLift 1  3 x 8–12');
    });

    test('caps at five exercises with overflow count', () {
      final lines = workoutWidgetText(_day('Push', 8), 1).body.split('\n');
      expect(lines, hasLength(6));
      expect(lines.last, '+3 more');
    });
  });

  group('dietWidgetText', () {
    test('under target', () {
      final text = dietWidgetText(
        calories: 1234.4,
        protein: 85.6,
        calorieTarget: 2000,
        proteinTarget: 150,
      );
      expect(text.calories, '1,234 / 2,000 kcal');
      expect(text.protein, '86 / 150 g protein');
      expect(text.remaining, '766 kcal left');
    });

    test('over target', () {
      final text = dietWidgetText(
        calories: 2300,
        protein: 10,
        calorieTarget: 2000,
        proteinTarget: 0,
      );
      expect(text.remaining, '300 kcal over');
      expect(text.protein, '10 g protein');
    });

    test('no targets', () {
      final text = dietWidgetText(
        calories: 500,
        protein: 0,
        calorieTarget: 0,
        proteinTarget: 0,
      );
      expect(text.calories, '500 kcal');
      expect(text.remaining, '');
    });
  });
}
