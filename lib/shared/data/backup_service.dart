import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart' hide Sha256;
import 'package:cryptography/cryptography.dart';
import 'package:custom_tracker/app/theme.dart';
import 'package:custom_tracker/app/theme_controller.dart';
import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/data/legacy_training.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class BackupException implements Exception {
  BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

enum BackupSection {
  foods('Food database'),
  diary('Diary'),
  images('Food and preset photos'),
  weights('Weights'),
  measurements('Measurements'),
  training('Training'),
  settings('Settings');

  const BackupSection(this.label);

  final String label;
}

class BackupOptions {
  const BackupOptions({required this.sections, this.from, this.to});

  final Set<BackupSection> sections;
  final DateTime? from;
  final DateTime? to;

  String? get fromKey => from == null ? null : dayKey(from!);
  String? get toKey => to == null ? null : dayKey(to!);
}

class BackupSummary {
  const BackupSummary({
    this.foods = 0,
    this.entries = 0,
    this.weights = 0,
    this.measurements = 0,
    this.sets = 0,
    this.images = 0,
  });

  final int foods;
  final int entries;
  final int weights;
  final int measurements;
  final int sets;
  final int images;

  @override
  String toString() {
    final parts = [
      if (foods > 0) '$foods foods',
      if (entries > 0) '$entries entries',
      if (weights > 0) '$weights weigh-ins',
      if (measurements > 0) '$measurements measurements',
      if (sets > 0) '$sets sets',
      if (images > 0) '$images images',
    ];
    return parts.isEmpty ? 'settings' : parts.join(', ');
  }
}

class BackupPlan {
  BackupPlan._({
    required this.sections,
    required this.lines,
    required this.from,
    required this.to,
    required this.legacy,
    required this.doc,
    required this.images,
  });

  final Set<BackupSection> sections;
  final List<String> lines;
  final String? from;
  final String? to;
  final bool legacy;
  final Map<String, Object?> doc;
  final Map<String, Uint8List> images;
}

class BackupService {
  BackupService._();

  static final BackupService instance = BackupService._();

  static const _formatVersion = 6;

  final _db = AppDatabase.instance;
  final _settings = SettingsStore.instance;

  Future<int> estimateSize(BackupOptions options) async {
    final collected = await _collect(options);
    var total = await Isolate.run(() => _jsonLength(collected.payload));
    for (final path in collected.images.values) {
      total += await File(path).length();
    }
    return total;
  }

  Future<File> export(BackupOptions options, {String passphrase = ''}) async {
    final bytes = await exportBytes(options, passphrase: passphrase);
    final dir = await getTemporaryDirectory();
    final stamp = dayKey(DateTime.now());
    final ext = passphrase.isEmpty ? 'zip' : 'cctb';
    final file = File(
      '${dir.path}/personal-training-tracker-backup-$stamp.$ext',
    );
    await file.writeAsBytes(bytes);
    return file;
  }

  Future<Uint8List> exportBytes(
    BackupOptions options, {
    String passphrase = '',
  }) async {
    final collected = await _collect(options);
    final job = _PackJob(collected.payload, collected.images, passphrase);
    try {
      return await Isolate.run(() => _pack(job));
    } catch (e) {
      throw BackupException('Could not write the backup: $e');
    }
  }

  bool isEncrypted(List<int> bytes) {
    if (bytes.length < _magicLength) return false;
    final head = utf8.decode(
      bytes.take(_magicLength).toList(),
      allowMalformed: true,
    );
    return head == _magicV1 || head == _magicV2;
  }

  Future<BackupPlan> read(List<int> bytes, {String passphrase = ''}) async {
    if (isEncrypted(bytes) && passphrase.isEmpty) {
      throw BackupException('This backup is encrypted. Enter its password.');
    }
    final _Unpacked unpacked;
    try {
      unpacked = await Isolate.run(() => _unpack(bytes, passphrase));
    } catch (_) {
      throw BackupException('That file is not a Repfuel backup.');
    }
    final error = unpacked.error;
    if (error != null) throw BackupException(error);
    return _plan(unpacked.doc!, unpacked.images);
  }

  Future<BackupSummary> import(
    List<int> bytes, {
    String passphrase = '',
  }) async => restore(await read(bytes, passphrase: passphrase));

  Future<BackupSummary> restore(BackupPlan plan) async {
    final doc = plan.doc;
    final sections = plan.sections;
    final (clause, args) = _range(plan.from, plan.to);

    List<Row> table(String name) =>
        (doc[name] as List? ?? const []).cast<Row>();

    final foods = table('foods');
    final foodsFull = sections.contains(BackupSection.foods);
    final legacy = plan.legacy && doc.containsKey('lift_logs')
        ? convertLegacyTraining(table('exercises'), table('lift_logs'))
        : null;
    List<Row> training(String name) => switch (name) {
      'exercise_defs' when legacy != null => legacy.defs,
      'exercises' when legacy != null => legacy.slots,
      'set_logs' when legacy != null => legacy.logs,
      _ => table(name),
    };

    var entries = table('entries');
    if (plan.legacy &&
        entries.isNotEmpty &&
        !entries.first.containsKey('calories_per_100g')) {
      entries = convertLegacyEntries(entries, foods);
    }

    var restoredEntries = 0;
    var restoredWeights = 0;
    var restoredMeasurements = 0;
    var restoredSets = 0;

    final db = await _db.database;
    try {
      await db.transaction((txn) async {
        if (sections.contains(BackupSection.diary)) {
          await txn.delete('entries', where: clause, whereArgs: args);
          await txn.delete('day_goals', where: clause, whereArgs: args);
        }
        if (sections.contains(BackupSection.weights)) {
          await txn.delete('weights', where: clause, whereArgs: args);
        }

        var foodMap = <Object?, int>{};
        if (foodsFull) {
          await _replaceFoods(
            txn,
            foods,
            table('presets'),
            table('preset_items'),
          );
        } else if (foods.isNotEmpty) {
          foodMap = await _mergeFoods(txn, foods);
        }

        if (sections.contains(BackupSection.diary)) {
          final valid = {
            for (final row in await txn.query('foods', columns: ['id']))
              row['id'],
          };
          for (final entry in entries) {
            final id = entry['food_id'];
            final link = id == null
                ? null
                : foodsFull
                ? (valid.contains(id) ? id : null)
                : foodMap[id];
            await txn.insert(
              'entries',
              {...entry, 'food_id': link}..remove('id'),
            );
          }
          for (final row in table('day_goals')) {
            await txn.insert(
              'day_goals',
              row,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
          restoredEntries = entries.length;
        }

        if (sections.contains(BackupSection.weights)) {
          for (final row in table('weights')) {
            await txn.insert('weights', {...row}..remove('id'));
          }
          restoredWeights = table('weights').length;
        }

        if (sections.contains(BackupSection.measurements)) {
          restoredMeasurements = await _restoreMeasurements(
            txn,
            table('measurement_types'),
            table('measurements'),
            clause,
            args,
          );
        }

        if (sections.contains(BackupSection.training)) {
          restoredSets = await _restoreTraining(txn, training, clause, args);
        }
      });
    } on DatabaseException catch (e) {
      throw BackupException('Restore failed, nothing was changed: $e');
    }

    if (plan.images.isNotEmpty) {
      final dir = await FoodImages.directory();
      for (final image in plan.images.entries) {
        await File(p.join(dir.path, image.key)).writeAsBytes(image.value);
      }
    }

    if (sections.contains(BackupSection.settings)) {
      await _applySettings(doc['settings']);
    }

    return BackupSummary(
      foods: foods.length,
      entries: restoredEntries,
      weights: restoredWeights,
      measurements: restoredMeasurements,
      sets: restoredSets,
      images: plan.images.length,
    );
  }

  Future<void> _replaceFoods(
    Transaction txn,
    List<Row> foods,
    List<Row> presets,
    List<Row> items,
  ) async {
    final links = await txn.query(
      'entries',
      columns: ['id', 'food_id'],
      where: 'food_id IS NOT NULL',
    );
    await txn.delete('presets');
    await txn.delete('foods');
    for (final row in _parentsFirst(foods)) {
      await txn.insert('foods', row);
    }
    final ids = {for (final row in foods) row['id']};
    final batch = txn.batch();
    for (final link in links) {
      if (!ids.contains(link['food_id'])) continue;
      batch.update(
        'entries',
        {'food_id': link['food_id']},
        where: 'id = ?',
        whereArgs: [link['id']],
      );
    }
    await batch.commit(noResult: true);

    final presetMap = <Object?, int>{};
    for (final preset in presets) {
      presetMap[preset['id']] = await txn.insert(
        'presets',
        {...preset}..remove('id'),
      );
    }
    for (final item in items) {
      final presetId = presetMap[item['preset_id']];
      if (presetId == null || !ids.contains(item['food_id'])) continue;
      await txn.insert(
        'preset_items',
        {...item, 'preset_id': presetId}..remove('id'),
      );
    }
  }

  static List<Row> _parentsFirst(List<Row> foods) {
    final ids = {for (final row in foods) row['id']};
    final done = <Object?>{};
    final ordered = <Row>[];
    var pending = [
      for (final row in foods)
        ids.contains(row['parent_id']) ? row : {...row, 'parent_id': null},
    ];
    while (pending.isNotEmpty) {
      final next = <Row>[];
      for (final row in pending) {
        final parent = row['parent_id'];
        if (parent == null || done.contains(parent)) {
          ordered.add(row);
          done.add(row['id']);
        } else {
          next.add(row);
        }
      }
      if (next.length == pending.length) {
        ordered.addAll([
          for (final row in next) {...row, 'parent_id': null},
        ]);
        break;
      }
      pending = next;
    }
    return ordered;
  }

  Future<Map<Object?, int>> _mergeFoods(
    Transaction txn,
    List<Row> foods,
  ) async {
    final map = <Object?, int>{};
    for (final row in _parentsFirst(foods)) {
      final barcode = row['barcode'] as String?;
      final parent = row['parent_id'] == null ? null : map[row['parent_id']];
      List<Row> hit = const [];
      if (barcode != null && barcode.isNotEmpty) {
        hit = await txn.query(
          'foods',
          columns: ['id', 'image_path'],
          where: 'barcode = ?',
          whereArgs: [barcode],
        );
      }
      if (hit.isEmpty && parent != null) {
        hit = await txn.query(
          'foods',
          columns: ['id', 'image_path'],
          where: 'parent_id = ? AND variant IS ?',
          whereArgs: [parent, row['variant']],
        );
      }
      if (hit.isEmpty && parent == null) {
        hit = await txn.query(
          'foods',
          columns: ['id', 'image_path'],
          where: 'id = ? AND name = ? AND parent_id IS NULL',
          whereArgs: [row['id'], row['name']],
        );
      }
      if (hit.isNotEmpty) {
        final id = hit.first['id'] as int;
        map[row['id']] = id;
        final image = row['image_path'] as String?;
        final current = hit.first['image_path'] as String?;
        if (image != null &&
            image.isNotEmpty &&
            (current == null || current.isEmpty)) {
          await txn.update(
            'foods',
            {'image_path': image},
            where: 'id = ?',
            whereArgs: [id],
          );
        }
        continue;
      }
      map[row['id']] = await txn.insert(
        'foods',
        {
          ...row,
          'barcode': barcode == null || barcode.isEmpty ? null : barcode,
          'parent_id': parent,
        }..remove('id'),
      );
    }
    return map;
  }

  Future<int> _restoreMeasurements(
    Transaction txn,
    List<Row> types,
    List<Row> rows,
    String? clause,
    List<Object?> args,
  ) async {
    await txn.delete('measurements', where: clause, whereArgs: args);
    if (clause == null) await txn.delete('measurement_types');
    final map = <Object?, int>{};
    for (final type in types) {
      final hit = await txn.query(
        'measurement_types',
        columns: ['id'],
        where: 'name = ?',
        whereArgs: [type['name']],
      );
      map[type['id']] = hit.isNotEmpty
          ? hit.first['id'] as int
          : await txn.insert('measurement_types', {...type}..remove('id'));
    }
    var count = 0;
    for (final row in rows) {
      final typeId = map[row['type_id']];
      if (typeId == null) continue;
      await txn.insert(
        'measurements',
        {...row, 'type_id': typeId}..remove('id'),
      );
      count++;
    }
    return count;
  }

  Future<int> _restoreTraining(
    Transaction txn,
    List<Row> Function(String) training,
    String? clause,
    List<Object?> args,
  ) async {
    var keptLogs = <Row>[];
    var keptDefs = <Row>[];
    var keptWorkouts = <Row>[];
    if (clause != null) {
      keptWorkouts = await txn.query(
        'workouts',
        where: 'NOT ($clause)',
        whereArgs: args,
      );
      keptLogs = await txn.query(
        'set_logs',
        where: 'NOT ($clause)',
        whereArgs: args,
      );
      keptDefs = await txn.query('exercise_defs');
    }
    await txn.delete('set_logs');
    await txn.delete('workouts');
    await txn.delete('exercises');
    await txn.delete('exercise_defs');
    await txn.delete('program_days');
    await txn.delete('program');
    for (final name in const [
      'program',
      'program_days',
      'exercise_defs',
      'exercises',
    ]) {
      for (final row in training(name)) {
        await txn.insert(name, row);
      }
    }
    final workoutMap = <Object?, int>{};
    for (final row in training('workouts')) {
      workoutMap[row['id']] = await txn.insert(
        'workouts',
        {...row}..remove('id'),
      );
    }
    final logs = training('set_logs');
    for (final row in logs) {
      final workout = row['workout_id'];
      await txn.insert(
        'set_logs',
        {...row, 'workout_id': workout == null ? null : workoutMap[workout]}
          ..remove('id'),
      );
    }

    final keptMap = <Object?, int>{};
    for (final row in keptWorkouts) {
      keptMap[row['id']] = await txn.insert('workouts', {...row}..remove('id'));
    }

    final oldDefs = {for (final def in keptDefs) def['id']: def};
    final remap = <Object?, int>{};
    for (final log in keptLogs) {
      final old = oldDefs[log['def_id']];
      if (old == null) continue;
      final id = remap[old['id']] ??= await _defFor(txn, old);
      final workout = log['workout_id'];
      await txn.insert(
        'set_logs',
        {
          ...log,
          'def_id': id,
          'workout_id': workout == null ? null : keptMap[workout],
        }..remove('id'),
      );
    }
    return logs.length;
  }

  Future<int> _defFor(Transaction txn, Row def) async {
    final hit = await txn.query(
      'exercise_defs',
      columns: ['id'],
      where: 'name_key = ?',
      whereArgs: [def['name_key']],
    );
    if (hit.isNotEmpty) return hit.first['id'] as int;
    return txn.insert('exercise_defs', {...def}..remove('id'));
  }

  Future<void> _applySettings(Object? settings) async {
    if (settings is! Map<String, Object?>) return;

    final target = settings['calorieTarget'];
    if (target is int && target > 0) await _settings.setCalorieTarget(target);
    final protein = settings['proteinTarget'];
    if (protein is int) await _settings.setProteinTarget(protein);
    if (settings.containsKey('goalWeight')) {
      final goal = settings['goalWeight'];
      await _settings.setGoalWeight(goal is num ? goal.toDouble() : null);
    }
    if (settings['goalMode'] is String) {
      await _settings.setGoalMode(GoalMode.parse(settings['goalMode']));
    }
    final tolerance = settings['goalTolerance'];
    if (tolerance is int) await _settings.setGoalTolerance(tolerance);
    final below = settings['goalBelow'];
    final above = settings['goalAbove'];
    if (below is int && above is int) {
      await _settings.setGoalRange(below, above);
    }
    final volume = settings['volumeTracking'];
    if (volume is bool) await _settings.setVolumeTracking(volume);
    final meals = settings['mealNames'];
    if (meals is List && meals.isNotEmpty) {
      await _settings.setMealNames([for (final name in meals) '$name']);
    }
    if (settings.containsKey('restDayCalories')) {
      final rest = settings['restDayCalories'];
      await _settings.setRestDayCalories(rest is int ? rest : null);
    }
    for (final unit in WeightUnit.values) {
      if (unit.name == settings['weightUnit']) {
        await _settings.setWeightUnit(unit);
      }
    }
    for (final unit in LengthUnit.values) {
      if (unit.name == settings['lengthUnit']) {
        await _settings.setLengthUnit(unit);
      }
    }

    final theme = settings['theme'];
    if (theme is Map<String, Object?>) {
      final controller = ThemeController.instance;
      for (final mode in AppThemeMode.values) {
        if (mode.name == theme['mode']) await controller.setMode(mode);
      }
      for (final palette in AppPalette.values) {
        if (palette.name == theme['palette']) {
          await controller.setPalette(palette);
        }
      }
      final from = theme['darkFrom'];
      final to = theme['darkTo'];
      await controller.setSchedule(
        from: from is int ? _time(from) : null,
        to: to is int ? _time(to) : null,
      );
    }
  }

  Future<_Collected> _collect(BackupOptions options) async {
    final sections = options.sections;
    if (sections.isEmpty) {
      throw BackupException('Select at least one section to export.');
    }
    final from = options.fromKey;
    final to = options.toKey;
    if (from != null && to != null && from.compareTo(to) > 0) {
      throw BackupException('The start date is after the end date.');
    }

    final db = await _db.database;
    final (clause, args) = _range(from, to);
    Future<List<Row>> dated(String name) =>
        db.query(name, where: clause, whereArgs: args);

    final payload = <String, Object?>{
      'format': _formatVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'manifest': {
        'sections': [
          for (final s in BackupSection.values)
            if (sections.contains(s)) s.name,
        ],
        'from': from,
        'to': to,
      },
    };

    final diary = sections.contains(BackupSection.diary);
    final images = sections.contains(BackupSection.images);
    final List<Row> foods;
    if (sections.contains(BackupSection.foods)) {
      foods = await db.query('foods');
    } else {
      final wanted = [
        if (diary)
          'id IN (SELECT food_id FROM entries WHERE food_id IS NOT NULL'
              '${clause == null ? '' : ' AND $clause'})',
        if (images) "(image_path IS NOT NULL AND image_path != '')",
      ];
      foods = wanted.isEmpty
          ? const []
          : await db.query(
              'foods',
              where: wanted.join(' OR '),
              whereArgs: diary && clause != null ? args : null,
            );
    }
    final foodRows = await _withParents(db, foods);
    if (foodRows.isNotEmpty) payload['foods'] = foodRows;

    List<Row> presets = const [];
    if (sections.contains(BackupSection.foods)) {
      presets = await db.query('presets', orderBy: 'position, id');
      payload['presets'] = presets;
      payload['preset_items'] = await db.query(
        'preset_items',
        orderBy: 'preset_id, position, id',
      );
    } else if (images) {
      presets = await db.query('presets');
    }

    if (diary) {
      payload['entries'] = await dated('entries');
      payload['day_goals'] = await dated('day_goals');
    }
    if (sections.contains(BackupSection.weights)) {
      payload['weights'] = await dated('weights');
    }
    if (sections.contains(BackupSection.measurements)) {
      payload['measurement_types'] = await db.query('measurement_types');
      payload['measurements'] = await dated('measurements');
    }
    if (sections.contains(BackupSection.training)) {
      payload['program'] = await db.query('program');
      payload['program_days'] = await db.query('program_days');
      payload['exercise_defs'] = await db.query('exercise_defs');
      payload['exercises'] = await db.query('exercises');
      payload['workouts'] = await db.query(
        'workouts',
        where: clause == null ? 'saved = 1' : 'saved = 1 AND $clause',
        whereArgs: args,
      );
      payload['set_logs'] = await db.query(
        'set_logs',
        where:
            '(workout_id IS NULL OR workout_id IN '
            '(SELECT id FROM workouts WHERE saved = 1))'
            '${clause == null ? '' : ' AND $clause'}',
        whereArgs: args,
      );
    }
    if (sections.contains(BackupSection.settings)) {
      payload['settings'] = await _settingsPayload();
    }

    final files = <String, String>{};
    if (images) {
      final dir = await FoodImages.directory();
      final owners = [...foodRows, ...presets];
      for (final owner in owners) {
        final name = owner['image_path'];
        if (name is! String || name.isEmpty || name != p.basename(name)) {
          continue;
        }
        final path = p.join(dir.path, name);
        if (await File(path).exists()) files[name] = path;
      }
    }
    return _Collected(payload, files);
  }

  Future<List<Row>> _withParents(Database db, List<Row> foods) async {
    final rows = [...foods];
    final ids = {for (final row in rows) row['id']};
    var missing = {
      for (final row in rows)
        if (row['parent_id'] != null && !ids.contains(row['parent_id']))
          row['parent_id'],
    };
    while (missing.isNotEmpty) {
      final found = await db.query(
        'foods',
        where: 'id IN (${List.filled(missing.length, '?').join(',')})',
        whereArgs: missing.toList(),
      );
      rows.addAll(found);
      ids.addAll(missing);
      missing = {
        for (final row in found)
          if (row['parent_id'] != null && !ids.contains(row['parent_id']))
            row['parent_id'],
      };
    }
    return rows;
  }

  Future<Map<String, Object?>> _settingsPayload() async {
    final theme = ThemeController.instance;
    int minutes(TimeOfDay t) => t.hour * 60 + t.minute;
    final (below, above) = await _settings.goalRange();
    return {
      'calorieTarget': await _settings.calorieTarget(),
      'proteinTarget': await _settings.proteinTarget(),
      'goalWeight': await _settings.goalWeight(),
      'goalMode': (await _settings.goalMode()).name,
      'goalTolerance': await _settings.goalTolerance(),
      'goalBelow': below,
      'goalAbove': above,
      'volumeTracking': await _settings.volumeTracking(),
      'mealNames': await _settings.mealNames(),
      'restDayCalories': await _settings.restDayCalories(),
      'weightUnit': Units.weight.name,
      'lengthUnit': Units.length.name,
      'theme': {
        'mode': theme.mode.name,
        'palette': theme.palette.name,
        'darkFrom': minutes(theme.darkFrom),
        'darkTo': minutes(theme.darkTo),
      },
    };
  }

  BackupPlan _plan(Map<String, Object?> doc, Map<String, Uint8List> images) {
    final format = doc['format'];
    final manifest = doc['manifest'];
    final legacy = manifest is! Map<String, Object?>;
    if (format is int && format > _formatVersion) {
      throw BackupException(
        'This backup was made by a newer version of the app.',
      );
    }

    final Set<BackupSection> sections;
    String? from;
    String? to;
    if (legacy) {
      if (doc['foods'] is! List) {
        throw BackupException('That file is not a Repfuel backup.');
      }
      sections = {
        BackupSection.foods,
        if (doc.containsKey('entries')) BackupSection.diary,
        if (doc.containsKey('weights')) BackupSection.weights,
        if (doc.containsKey('measurements')) BackupSection.measurements,
        if (doc.containsKey('exercises') || doc.containsKey('program_days'))
          BackupSection.training,
        if (doc['settings'] is Map) BackupSection.settings,
      };
    } else {
      final names = manifest['sections'];
      sections = {
        if (names is List)
          for (final s in BackupSection.values)
            if (names.contains(s.name)) s,
      };
      from = manifest['from'] as String?;
      to = manifest['to'] as String?;
    }

    int count(String name) => (doc[name] as List? ?? const []).length;
    final span = switch ((from, to)) {
      (null, null) => 'for all dates',
      (final f?, null) => 'from $f',
      (null, final t?) => 'up to $t',
      (final f?, final t?) => 'from $f to $t',
    };

    final lines = <String>[
      if (sections.contains(BackupSection.foods))
        'Food database: all current foods and presets are replaced by ${count('foods')} foods and ${count('presets')} presets from the file.'
      else if (count('foods') > 0)
        'Foods used by the file (${count('foods')}) are merged into your food database. None are deleted.',
      if (sections.contains(BackupSection.diary))
        'Diary: entries and daily goals $span are replaced (${count('entries')} entries in the file).',
      if (sections.contains(BackupSection.images) && images.isNotEmpty)
        'Photos: ${images.length} images are added.',
      if (sections.contains(BackupSection.weights))
        'Weights: weigh-ins $span are replaced (${count('weights')} in the file).',
      if (sections.contains(BackupSection.measurements))
        'Measurements: measurements $span are replaced (${count('measurements')} in the file).',
      if (sections.contains(BackupSection.training))
        'Training: program, days and exercises are replaced, and logged sets $span.',
      if (sections.contains(BackupSection.settings))
        'Settings: targets, units and appearance are replaced.',
    ];
    if (lines.isEmpty) {
      throw BackupException('That backup contains nothing to restore.');
    }
    lines.add('Everything else in the app stays as it is.');

    return BackupPlan._(
      sections: sections,
      lines: lines,
      from: from,
      to: to,
      legacy: legacy,
      doc: doc,
      images: images,
    );
  }

  static (String?, List<Object?>) _range(String? from, String? to) {
    final conditions = [
      if (from != null) 'day >= ?',
      if (to != null) 'day <= ?',
    ];
    return (conditions.isEmpty ? null : conditions.join(' AND '), [?from, ?to]);
  }

  static TimeOfDay _time(int minutes) =>
      TimeOfDay(hour: minutes ~/ 60 % 24, minute: minutes % 60);
}

const _magicV1 = 'CCTB1';
const _magicV2 = 'CCTB2';
const _magicLength = 5;
const _saltLength = 16;
const _nonceLength = 12;
const _macLength = 16;

final _cipher = AesGcm.with256bits();
final _kdf = Pbkdf2(
  macAlgorithm: Hmac(Sha256()),
  iterations: 120000,
  bits: 256,
);

class _Collected {
  const _Collected(this.payload, this.images);

  final Map<String, Object?> payload;
  final Map<String, String> images;
}

class _PackJob {
  const _PackJob(this.payload, this.images, this.passphrase);

  final Map<String, Object?> payload;
  final Map<String, String> images;
  final String passphrase;
}

class _Unpacked {
  const _Unpacked.ok(this.doc, this.images) : error = null;
  const _Unpacked.fail(this.error) : doc = null, images = const {};

  final Map<String, Object?>? doc;
  final Map<String, Uint8List> images;
  final String? error;
}

int _jsonLength(Map<String, Object?> payload) =>
    utf8.encode(jsonEncode(payload)).length;

Future<Uint8List> _pack(_PackJob job) async {
  final archive = Archive()
    ..addFile(
      ArchiveFile.bytes('data.json', utf8.encode(jsonEncode(job.payload))),
    );
  for (final image in job.images.entries) {
    archive.addFile(
      ArchiveFile.bytes(
        'images/${image.key}',
        await File(image.value).readAsBytes(),
      ),
    );
  }
  final zip = Uint8List.fromList(ZipEncoder().encode(archive));
  if (job.passphrase.isEmpty) return zip;

  final random = Random.secure();
  final salt = List<int>.generate(_saltLength, (_) => random.nextInt(256));
  final key = await _kdf.deriveKeyFromPassword(
    password: job.passphrase,
    nonce: salt,
  );
  final box = await _cipher.encrypt(zip, secretKey: key);
  return Uint8List.fromList([
    ...utf8.encode(_magicV2),
    ...salt,
    ...box.concatenation(),
  ]);
}

Future<_Unpacked> _unpack(List<int> bytes, String passphrase) async {
  const notBackup = _Unpacked.fail('That file is not a Repfuel backup.');
  List<int> content = bytes;

  final head = bytes.length < _magicLength
      ? ''
      : utf8.decode(bytes.take(_magicLength).toList(), allowMalformed: true);
  if (head == _magicV1 || head == _magicV2) {
    final body = bytes.sublist(_magicLength);
    if (body.length < _saltLength + _nonceLength + _macLength) {
      return const _Unpacked.fail('Backup file is truncated.');
    }
    final key = await _kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: body.sublist(0, _saltLength),
    );
    final box = SecretBox.fromConcatenation(
      body.sublist(_saltLength),
      nonceLength: _nonceLength,
      macLength: _macLength,
    );
    try {
      content = await _cipher.decrypt(box, secretKey: key);
    } catch (_) {
      return const _Unpacked.fail('Wrong password, or the file is damaged.');
    }
  }

  final images = <String, Uint8List>{};
  List<int>? json;
  if (content.length > 3 && content[0] == 0x50 && content[1] == 0x4b) {
    try {
      for (final file in ZipDecoder().decodeBytes(content).files) {
        if (!file.isFile) continue;
        if (file.name == 'data.json') {
          json = file.readBytes();
        } else if (file.name.startsWith('images/')) {
          final name = p.basename(file.name);
          if (name.isNotEmpty && name != '.' && name != '..') {
            images[name] = file.readBytes()!;
          }
        }
      }
    } catch (_) {
      return notBackup;
    }
    if (json == null) return notBackup;
  } else {
    json = content;
  }

  try {
    final decoded = jsonDecode(utf8.decode(json));
    if (decoded is! Map<String, Object?>) return notBackup;
    return _Unpacked.ok(decoded, images);
  } catch (_) {
    return notBackup;
  }
}
