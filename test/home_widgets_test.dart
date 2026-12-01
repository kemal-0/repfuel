import 'dart:convert';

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
      expect(text.title, 'Rest');
      expect(text.subtitle, 'Monday');
      expect(text.exercises, '[]');
      expect(workoutWidgetText(null, 3).title, 'Rest');
      expect(workoutWidgetText(_day('Recovery', 0), 1).title, 'Recovery');
    });

    test('lists every exercise with scheme', () {
      final text = workoutWidgetText(_day('Push', 8), 1);
      expect(text.title, 'Push');
      final items = jsonDecode(text.exercises) as List;
      expect(items, hasLength(8));
      expect(items.first, {'n': 'Lift 0', 's': '3 x 8–12'});
    });

    test('unnamed training day uses weekday', () {
      expect(workoutWidgetText(_day('', 2), 2).title, 'Tuesday');
    });

    test('includes last weight', () {
      final day = ProgramDay(
        id: 1,
        weekday: 1,
        name: 'Push',
        exercises: [
          Exercise(
            id: 1,
            defId: 1,
            dayId: 1,
            name: 'Bench',
            kind: ExerciseKind.weighted,
            sets: 3,
            target: const TargetRange(8, 12),
            rest: null,
            position: 0,
            currentKg: 60,
          ),
        ],
      );
      final items = jsonDecode(workoutWidgetText(day, 1).exercises) as List;
      expect((items.single as Map)['w'], contains('60'));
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
      expect(text.headline, '766');
      expect(text.headlineLabel, 'kcal left');
      expect(text.caloriesPercent, 62);
      expect(text.proteinPercent, 57);
      expect(text.over, false);
    });

    test('over target', () {
      final text = dietWidgetText(
        calories: 2300,
        protein: 10,
        calorieTarget: 2000,
        proteinTarget: 0,
      );
      expect(text.remaining, '300 kcal over');
      expect(text.headline, '300');
      expect(text.caloriesPercent, 100);
      expect(text.over, true);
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
      expect(text.headline, '500');
      expect(text.headlineLabel, 'kcal eaten');
    });
  });
}
