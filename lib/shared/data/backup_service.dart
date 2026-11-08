import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/legacy_training.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:path_provider/path_provider.dart';

class BackupException implements Exception {
  BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

class BackupSummary {
  const BackupSummary({
    required this.foods,
    required this.entries,
    required this.weights,
  });

  final int foods;
  final int entries;
  final int weights;

  @override
  String toString() =>
      '$foods foods, $entries entries, $weights weigh-ins';
}

class BackupService {
  BackupService._();

  static final BackupService instance = BackupService._();

  static const _magic = 'CCTB1';
  static const _formatVersion = 3;
  static const _saltLength = 16;
  static const _nonceLength = 12;
  static const _macLength = 16;

  static final _cipher = AesGcm.with256bits();
  static final _kdf = Pbkdf2(
    macAlgorithm: Hmac(Sha256()),
    iterations: 120000,
    bits: 256,
  );

  final _db = AppDatabase.instance;
  final _settings = SettingsStore.instance;

  Future<File> export({String passphrase = ''}) async {
    final db = await _db.database;
    final payload = {
      'format': _formatVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': {
        'calorieTarget': await _settings.calorieTarget(),
        'proteinTarget': await _settings.proteinTarget(),
        'goalWeight': await _settings.goalWeight(),
      },
      'foods': await db.query('foods'),
      'entries': await db.query('entries'),
      'weights': await db.query('weights'),
      'program': await db.query('program'),
      'program_days': await db.query('program_days'),
      'exercise_defs': await db.query('exercise_defs'),
      'exercises': await db.query('exercises'),
      'set_logs': await db.query('set_logs'),
      'day_goals': await db.query('day_goals'),
      'measurement_types': await db.query('measurement_types'),
      'measurements': await db.query('measurements'),
    };

    final json = utf8.encode(jsonEncode(payload));
    final dir = await getTemporaryDirectory();
    final stamp = dayKey(DateTime.now());

    if (passphrase.isEmpty) {
      final file = File('${dir.path}/calory-backup-$stamp.json');
      await file.writeAsBytes(json);
      return file;
    }

    final salt = _randomBytes(_saltLength);
    final key = await _kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    final box = await _cipher.encrypt(json, secretKey: key);

    final file = File('${dir.path}/calory-backup-$stamp.cctb');
    await file.writeAsBytes(
      Uint8List.fromList([
        ...utf8.encode(_magic),
        ...salt,
        ...box.concatenation(),
      ]),
    );
    return file;
  }

  bool isEncrypted(List<int> bytes) {
    if (bytes.length < _magic.length) return false;
    return utf8.decode(bytes.take(_magic.length).toList(), allowMalformed: true) ==
        _magic;
  }

  Future<BackupSummary> import(List<int> bytes, {String passphrase = ''}) async {
    late final List<int> json;

    if (isEncrypted(bytes)) {
      if (passphrase.isEmpty) {
        throw BackupException('This backup is encrypted. Enter its password.');
      }
      final body = bytes.sublist(_magic.length);
      if (body.length < _saltLength + _nonceLength + _macLength) {
        throw BackupException('Backup file is truncated.');
      }
      final salt = body.sublist(0, _saltLength);
      final key = await _kdf.deriveKeyFromPassword(
        password: passphrase,
        nonce: salt,
      );
      final box = SecretBox.fromConcatenation(
        body.sublist(_saltLength),
        nonceLength: _nonceLength,
        macLength: _macLength,
      );
      try {
        json = await _cipher.decrypt(box, secretKey: key);
      } catch (_) {
        throw BackupException('Wrong password, or the file is damaged.');
      }
    } else {
      json = bytes;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(json));
    } catch (_) {
      throw BackupException('That file is not a Calory Tracker backup.');
    }
    if (decoded is! Map<String, Object?> || decoded['foods'] is! List) {
      throw BackupException('That file is not a Calory Tracker backup.');
    }

    final doc = decoded;
    final foods = (doc['foods'] as List).cast<Map<String, Object?>>();
    final entries = (doc['entries'] as List? ?? const [])
        .cast<Map<String, Object?>>();
    final weights = (doc['weights'] as List? ?? const [])
        .cast<Map<String, Object?>>();

    List<Map<String, Object?>> table(String name) =>
        (doc[name] as List? ?? const []).cast<Map<String, Object?>>();

    final legacy = doc.containsKey('lift_logs')
        ? convertLegacyTraining(table('exercises'), table('lift_logs'))
        : null;
    List<Map<String, Object?>> training(String name) => switch (name) {
      'exercise_defs' when legacy != null => legacy.defs,
      'exercises' when legacy != null => legacy.slots,
      'set_logs' when legacy != null => legacy.logs,
      _ => table(name),
    };

    final db = await _db.database;
    await db.transaction((txn) async {
      for (final name in _restoreOrder.reversed) {
        await txn.delete(name);
      }
      for (final row in foods) {
        await txn.insert('foods', row);
      }
      final legacyEntries =
          entries.isNotEmpty && !entries.first.containsKey('calories_per_100g');
      for (final row in legacyEntries ? convertLegacyEntries(entries, foods) : entries) {
        await txn.insert('entries', row);
      }
      for (final row in weights) {
        await txn.insert('weights', row);
      }
      for (final name in _trainingTables) {
        for (final row in training(name)) {
          await txn.insert(name, row);
        }
      }
    });

    final settings = doc['settings'];
    if (settings is Map<String, Object?>) {
      final target = settings['calorieTarget'];
      if (target is int && target > 0) {
        await _settings.setCalorieTarget(target);
      }
      final protein = settings['proteinTarget'];
      if (protein is int) {
        await _settings.setProteinTarget(protein);
      }
      final goal = settings['goalWeight'];
      await _settings.setGoalWeight(goal is num ? goal.toDouble() : null);
    }

    return BackupSummary(
      foods: foods.length,
      entries: entries.length,
      weights: weights.length,
    );
  }

  static const _trainingTables = [
    'program',
    'program_days',
    'exercise_defs',
    'exercises',
    'set_logs',
    'day_goals',
    'measurement_types',
    'measurements',
  ];

  static const _restoreOrder = [
    'foods',
    'entries',
    'weights',
    ..._trainingTables,
  ];

  static List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }
}
