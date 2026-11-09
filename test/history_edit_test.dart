import 'package:custom_tracker/features/training/data/measurements_repository.dart';
import 'package:custom_tracker/features/weight/data/weight_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/models/weight_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final weights = WeightRepository(AppDatabase.instance);
  final measurements = MeasurementsRepository(AppDatabase.instance);

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.deleteDatabase(
      join(await getDatabasesPath(), 'calory_tracker.db'),
    );
  });

  setUp(() async {
    final db = await AppDatabase.instance.database;
    await db.delete('weights');
    await db.delete('measurements');
    await db.delete('measurement_types');
  });

  group('weights', () {
    test('lists newest first and edits in place', () async {
      await weights.log(WeightEntry(kg: 80, loggedAt: DateTime(2026, 3, 1)));
      await weights.log(WeightEntry(kg: 79, loggedAt: DateTime(2026, 3, 2)));
      var all = await weights.all();
      expect(all.map((e) => e.kg), [79, 80]);

      await weights.update(all.last.id!, 81.5);
      all = await weights.all();
      expect(all.length, 2);
      expect(all.last.kg, 81.5);
      expect(all.last.loggedAt, DateTime(2026, 3, 1));
    });

    test('undo restores the exact entry', () async {
      await weights.log(
        WeightEntry(kg: 80, loggedAt: DateTime(2026, 3, 1, 7, 45)),
      );
      final original = (await weights.all()).single;
      await weights.remove(original.id!);
      expect(await weights.all(), isEmpty);

      await weights.restore(original);
      final restored = (await weights.all()).single;
      expect(restored.id, original.id);
      expect(restored.kg, 80);
      expect(restored.loggedAt, original.loggedAt);
    });

    test('undo replaces a weigh-in logged on the same day meanwhile', () async {
      await weights.log(WeightEntry(kg: 80, loggedAt: DateTime(2026, 3, 1)));
      final original = (await weights.all()).single;
      await weights.remove(original.id!);
      await weights.log(WeightEntry(kg: 70, loggedAt: DateTime(2026, 3, 1)));

      await weights.restore(original);
      final all = await weights.all();
      expect(all.length, 1);
      expect(all.single.kg, 80);
    });
  });

  group('measurements', () {
    late int typeId;

    setUp(() async {
      await measurements.addType('Waist');
      typeId = (await measurements.types()).single.id;
      await measurements.log(typeId, 90, on: DateTime(2026, 3, 1));
      await measurements.log(typeId, 89, on: DateTime(2026, 3, 8, 9, 30));
    });

    test('lists newest first and edits in place', () async {
      var records = await measurements.records(typeId);
      expect(records.map((r) => r.cm), [89, 90]);

      await measurements.update(records.last.id, 91.2);
      records = await measurements.records(typeId);
      expect(records.length, 2);
      expect(records.last.cm, 91.2);
      expect(records.last.day, '2026-03-01');
    });

    test('undo restores the exact record', () async {
      final original = (await measurements.records(typeId)).first;
      await measurements.remove(original.id);
      expect((await measurements.records(typeId)).length, 1);

      await measurements.restore(original);
      final restored = (await measurements.records(typeId)).first;
      expect(restored.id, original.id);
      expect(restored.cm, 89);
      expect(restored.day, '2026-03-08');
      expect(restored.loggedAt, original.loggedAt);
    });

    test('undo replaces a value logged on the same day meanwhile', () async {
      final original = (await measurements.records(typeId)).first;
      await measurements.remove(original.id);
      await measurements.log(typeId, 70, on: DateTime(2026, 3, 8));

      await measurements.restore(original);
      final records = await measurements.records(typeId);
      expect(records.length, 2);
      expect(records.first.cm, 89);
    });
  });
}
