import 'package:custom_tracker/features/training/data/split_parser.dart';
import 'package:custom_tracker/features/training/data/training_types.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('headers', () {
    test('English names and short forms', () {
      final days = parseSplitText(
        'Monday: Push\n- Bench 4x8\nTue - Pull\n- Row 3x10\nSUN:\n- Walk',
      );
      expect(days.map((day) => day.weekday), [1, 2, 7]);
      expect(days[0].name, 'Push');
      expect(days[1].name, 'Pull');
      expect(days[2].name, '');
      expect(days[2].exercises.single.name, 'Walk');
    });

    test('Turkish names including dotted and dotless I', () {
      final days = parseSplitText(
        'Pazartesi - Göğüs\n- Bench 4x8\n'
        'SALI: Sırt\n- Row 3x10\n'
        'Çarşamba: Bacak\n- Squat 3x8\n'
        'PERŞEMBE: Omuz\n- Press 3x8\n'
        'Cuma: Kol\n- Curl 3x12\n'
        'Cmt: Karın\n- Plank 3x30s\n'
        'PAZAR: İzin',
      );
      expect(days.map((day) => day.weekday), [1, 2, 3, 4, 5, 6, 7]);
      expect(days[0].name, 'Göğüs');
      expect(days[6].isRest, isTrue);
    });

    test('rest day names', () {
      final days = parseSplitText(
        'Monday: Rest\nTuesday: off\nWednesday: Dinlenme\nThursday: izin',
      );
      expect(days.length, 4);
      expect(days.every((day) => day.isRest), isTrue);
    });

    test('text before the first header is ignored', () {
      final days = parseSplitText('My plan\n4x8 nonsense\n\nMonday: A\n- Row');
      expect(days.length, 1);
      expect(days.single.exercises.single.name, 'Row');
    });
  });

  group('schemes', () {
    ParsedExercise one(String line) =>
        parseSplitText('Monday: X\n$line').single.exercises.single;

    test('plain and ranged', () {
      final plain = one('- Squat 4x8');
      expect(plain.sets, 4);
      expect(plain.target.min, 8);
      expect(plain.target.max, 8);
      expect(plain.kind, ExerciseKind.weighted);

      final ranged = one('* Bench press 4 x 8-10');
      expect(ranged.name, 'Bench press');
      expect(ranged.target.min, 8);
      expect(ranged.target.max, 10);
    });

    test('unicode separators and words', () {
      expect(one('- Row 4×8–10').target.max, 10);
      expect(one('- Row 4*8').sets, 4);
      expect(one('- Row 4 sets of 8').target.min, 8);
      expect(one('- Row 4 set 8-12').target.max, 12);
    });

    test('numbered bullets and scheme first', () {
      expect(one('1. Deadlift 3x5').name, 'Deadlift');
      expect(one('2) Deadlift 3x5').name, 'Deadlift');
      expect(one('• 3x5 Deadlift').name, 'Deadlift');
      expect(one('- Pull-ups: 4x6-8').name, 'Pull-ups');
    });

    test('seconds and minutes', () {
      final plank = one('- Plank 3x45s');
      expect(plank.kind, ExerciseKind.isometric);
      expect(plank.target.min, 45);
      final range = one('- Hang 3 x 30-40 sec');
      expect(range.target.max, 40);
      final minutes = one('- Wall sit 2x1 min');
      expect(minutes.target.min, 60);
      expect(minutes.kind, ExerciseKind.isometric);
      expect(one('- Plank 3x1 dk').target.min, 60);
    });

    test('metres and kilometres', () {
      final carry = one('- Farmer walk 3x40m');
      expect(carry.kind, ExerciseKind.distance);
      expect(carry.target.min, 40);
      final run = one('- Run 1x2 km');
      expect(run.target.min, 2000);
      expect(run.kind, ExerciseKind.distance);
      expect(one('- Sled 4x20 metre').kind, ExerciseKind.distance);
    });

    test('line without a scheme uses defaults', () {
      final exercise = one('- Face pulls');
      expect(exercise.name, 'Face pulls');
      expect(exercise.sets, 3);
      expect(exercise.target.min, 8);
      expect(exercise.target.max, 12);
      expect(exercise.rest, isNull);
    });
  });

  group('rest', () {
    ParsedExercise one(String line) =>
        parseSplitText('Monday: X\n$line').single.exercises.single;

    test('rest keyword forms', () {
      final range = one('- Bench 4x8 rest 60-90');
      expect(range.name, 'Bench');
      expect(range.rest!.min, 60);
      expect(range.rest!.max, 90);
      expect(one('- Bench 4x8 dinlenme 90').rest!.min, 90);
      expect(one('- Bench 4x8 (rest 2 min)').rest!.min, 120);
    });

    test('value before the keyword', () {
      final exercise = one('- Bench 4x8 90s rest');
      expect(exercise.rest!.min, 90);
      expect(exercise.target.max, 8);
      expect(exercise.name, 'Bench');
    });

    test('clock times', () {
      final exercise = one('- Squat 4x6 rest 1:30-2:00');
      expect(exercise.rest!.min, 90);
      expect(exercise.rest!.max, 120);
    });
  });

  group('robustness', () {
    test('junk never throws', () {
      for (final input in [
        '',
        '   \n\n',
        '!!!???',
        ':',
        '- \n* \n•',
        'Monday',
        'Monday:\n-',
        'Monday: x\n0x0\n99999999999999999999x5',
        'Monday: x\n- rest\n- 4x',
        'x' * 10000,
      ]) {
        expect(() => parseSplitText(input), returnsNormally);
      }
    });

    test('junk yields no days', () {
      expect(parseSplitText('hello world\n- bench 4x8'), isEmpty);
    });

    test('splitFormatExample parses', () {
      final days = parseSplitText(splitFormatExample);
      expect(days.map((day) => day.weekday), [1, 2, 3, 4]);
      expect(days[2].isRest, isTrue);
      expect(days[0].exercises.first.rest!.min, 90);
    });
  });
}
