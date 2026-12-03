import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/data/legacy_training.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const _fileName = 'calory_tracker.db';
  static const _version = 11;

  Future<Database>? _opening;

  Future<Database> get database => _opening ??= _open();

  Future<Database> _open() async {
    final path = join(await getDatabasesPath(), _fileName);
    return openDatabase(
      path,
      version: _version,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE foods (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        brand TEXT,
        barcode TEXT,
        source TEXT NOT NULL DEFAULT 'off',
        image_url TEXT,
        calories_per_100g REAL NOT NULL,
        protein_per_100g REAL NOT NULL DEFAULT 0,
        carbs_per_100g REAL NOT NULL DEFAULT 0,
        fat_per_100g REAL NOT NULL DEFAULT 0,
        basis TEXT NOT NULL DEFAULT 'g',
        piece_grams REAL,
        image_path TEXT,
        micros TEXT,
        category TEXT,
        cup_grams REAL,
        parent_id INTEGER REFERENCES foods(id) ON DELETE CASCADE,
        variant TEXT
      )
    ''');

    await _createEntries(db);
    await db.execute(_goalsSchema);
    for (final statement in _presetSchema) {
      await db.execute(statement);
    }

    await db.execute('''
      CREATE TABLE weights (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        day TEXT NOT NULL UNIQUE,
        kg REAL NOT NULL,
        logged_at INTEGER NOT NULL
      )
    ''');

    await db.execute('CREATE UNIQUE INDEX idx_foods_barcode ON foods(barcode)');
    await db.execute('CREATE INDEX idx_weights_day ON weights(day)');
    await _createTraining(db);
  }

  static const _presetSchema = [
    '''
      CREATE TABLE presets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        image_path TEXT,
        position INTEGER NOT NULL DEFAULT 0
      )
    ''',
    '''
      CREATE TABLE preset_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        preset_id INTEGER NOT NULL REFERENCES presets(id) ON DELETE CASCADE,
        food_id INTEGER NOT NULL REFERENCES foods(id) ON DELETE CASCADE,
        grams REAL NOT NULL,
        entered_amount REAL,
        entered_unit TEXT,
        position INTEGER NOT NULL DEFAULT 0
      )
    ''',
  ];

  static const _goalsSchema = '''
    CREATE TABLE day_goals (
      day TEXT PRIMARY KEY,
      calorie_target INTEGER NOT NULL,
      protein_target INTEGER NOT NULL DEFAULT 0,
      mode TEXT NOT NULL DEFAULT 'maintain',
      tolerance INTEGER NOT NULL DEFAULT 5,
      custom INTEGER NOT NULL DEFAULT 0,
      range_below INTEGER NOT NULL DEFAULT 0,
      range_above INTEGER NOT NULL DEFAULT 0
    )
  ''';

  static const _swapsSchema = '''
    CREATE TABLE IF NOT EXISTS day_swaps (
      day TEXT PRIMARY KEY,
      weekday INTEGER NOT NULL
    )
  ''';

  static Future<void> _createEntries(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        food_id INTEGER REFERENCES foods(id) ON DELETE SET NULL,
        meal TEXT,
        grams REAL NOT NULL,
        logged_at INTEGER NOT NULL,
        day TEXT NOT NULL,
        name TEXT NOT NULL,
        brand TEXT,
        is_custom INTEGER NOT NULL DEFAULT 0,
        is_text INTEGER NOT NULL DEFAULT 0,
        basis TEXT NOT NULL DEFAULT 'g',
        calories_per_100g REAL NOT NULL,
        protein_per_100g REAL NOT NULL DEFAULT 0,
        carbs_per_100g REAL NOT NULL DEFAULT 0,
        fat_per_100g REAL NOT NULL DEFAULT 0,
        micros TEXT,
        entered_amount REAL,
        entered_unit TEXT,
        origin TEXT,
        origin_label TEXT
      )
    ''');
    await db.execute('CREATE INDEX idx_entries_day ON entries(day)');
  }

  static const _workoutsSchema = '''
    CREATE TABLE workouts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      day TEXT NOT NULL,
      weekday INTEGER NOT NULL,
      name TEXT NOT NULL DEFAULT '',
      signature TEXT NOT NULL DEFAULT '',
      started_at INTEGER NOT NULL,
      ended_at INTEGER,
      rest_seconds INTEGER NOT NULL DEFAULT 0,
      saved INTEGER NOT NULL DEFAULT 0
    )
  ''';

  static const _exerciseSchema = [
    _workoutsSchema,
    '''
      CREATE TABLE exercise_defs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        name_key TEXT NOT NULL UNIQUE,
        kind TEXT NOT NULL DEFAULT 'weighted',
        weight_step REAL
      )
    ''',
    '''
      CREATE TABLE exercises (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        day_id INTEGER NOT NULL REFERENCES program_days(id) ON DELETE CASCADE,
        def_id INTEGER NOT NULL REFERENCES exercise_defs(id) ON DELETE CASCADE,
        sets INTEGER NOT NULL DEFAULT 3,
        target_min INTEGER NOT NULL DEFAULT 8,
        target_max INTEGER NOT NULL DEFAULT 8,
        rest_min INTEGER,
        rest_max INTEGER,
        position INTEGER NOT NULL DEFAULT 0
      )
    ''',
    '''
      CREATE TABLE set_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        def_id INTEGER NOT NULL REFERENCES exercise_defs(id) ON DELETE CASCADE,
        day TEXT NOT NULL,
        set_index INTEGER NOT NULL DEFAULT 0,
        kg REAL,
        amount REAL,
        logged_at INTEGER NOT NULL,
        workout_id INTEGER REFERENCES workouts(id) ON DELETE CASCADE
      )
    ''',
    'CREATE INDEX idx_set_logs_def ON set_logs(def_id, day)',
    'CREATE INDEX idx_set_logs_day ON set_logs(day)',
  ];

  static const _trainingSchema = [
    '''
      CREATE TABLE program (
        id INTEGER PRIMARY KEY,
        name TEXT NOT NULL,
        end_date TEXT
      )
    ''',
    '''
      CREATE TABLE program_days (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        weekday INTEGER NOT NULL UNIQUE,
        name TEXT NOT NULL DEFAULT ''
      )
    ''',
    _swapsSchema,
    ..._exerciseSchema,
    '''
      CREATE TABLE measurement_types (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        position INTEGER NOT NULL DEFAULT 0
      )
    ''',
    '''
      CREATE TABLE measurements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type_id INTEGER NOT NULL REFERENCES measurement_types(id) ON DELETE CASCADE,
        cm REAL NOT NULL,
        day TEXT NOT NULL,
        logged_at INTEGER NOT NULL,
        UNIQUE(type_id, day)
      )
    ''',
    'CREATE INDEX idx_measurements_type ON measurements(type_id, day)',
  ];

  static const _defaultDays = ['', '', '', '', '', '', ''];

  static const _defaultMeasurements = [
    'Waist',
    'Chest',
    'Shoulders',
    'Upper arm',
    'Thigh',
    'Hips',
    'Neck',
  ];

  Future<void> _createTraining(DatabaseExecutor db) async {
    for (final statement in _trainingSchema) {
      await db.execute(statement);
    }
    await db.insert('program', {'id': 1, 'name': 'My split', 'end_date': null});
    for (var weekday = 1; weekday <= 7; weekday++) {
      await db.insert('program_days', {
        'weekday': weekday,
        'name': _defaultDays[weekday - 1],
      });
    }
    for (var i = 0; i < _defaultMeasurements.length; i++) {
      await db.insert('measurement_types', {
        'name': _defaultMeasurements[i],
        'position': i,
      });
    }
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE foods ADD COLUMN brand TEXT');
      await db.execute('ALTER TABLE foods ADD COLUMN barcode TEXT');
      await db.execute('ALTER TABLE foods ADD COLUMN image_url TEXT');
      await db.execute(
        'CREATE UNIQUE INDEX idx_foods_barcode ON foods(barcode)',
      );
    }
    if (oldVersion < 3) {
      await db.execute('PRAGMA foreign_keys = OFF');
      await db.execute('''
        CREATE TABLE entries_new (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          food_id INTEGER REFERENCES foods(id) ON DELETE CASCADE,
          meal TEXT,
          grams REAL NOT NULL,
          logged_at INTEGER NOT NULL,
          day TEXT NOT NULL,
          ad_hoc_name TEXT,
          ad_hoc_calories_per_100g REAL,
          ad_hoc_protein_per_100g REAL,
          ad_hoc_carbs_per_100g REAL,
          ad_hoc_fat_per_100g REAL
        )
      ''');
      await db.execute('''
        INSERT INTO entries_new (id, food_id, grams, logged_at, day)
        SELECT id, food_id, grams, logged_at, day FROM entries
      ''');
      await db.execute('DROP TABLE entries');
      await db.execute('ALTER TABLE entries_new RENAME TO entries');
      await db.execute('CREATE INDEX idx_entries_day ON entries(day)');

      await db.execute('''
        CREATE TABLE weights (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          day TEXT NOT NULL UNIQUE,
          kg REAL NOT NULL,
          logged_at INTEGER NOT NULL
        )
      ''');
      await db.execute('CREATE INDEX idx_weights_day ON weights(day)');
      await db.execute('PRAGMA foreign_keys = ON');
    }
    if (oldVersion < 4) {
      await db.execute(
        "ALTER TABLE foods ADD COLUMN source TEXT NOT NULL DEFAULT 'off'",
      );
    }
    if (oldVersion < 5) {
      await _createTraining(db);
    } else if (oldVersion < 6) {
      await migrateExerciseCatalog(db);
    }
    if (oldVersion < 7) {
      await migrateFoodSnapshots(db);
    }
    if (oldVersion < 9) await migrateRound2(db);
    if (oldVersion < 10) {
      await _addColumn(db, 'exercise_defs', 'weight_step REAL');
    }
    if (oldVersion < 11) {
      await db.execute(_swapsSchema);
      for (final column in const ['range_below', 'range_above']) {
        await _addColumn(db, 'day_goals', '$column INTEGER NOT NULL DEFAULT 0');
      }
    }
  }

  static Future<void> _addColumn(
    DatabaseExecutor db,
    String table,
    String definition,
  ) async {
    final name = definition.split(' ').first;
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    if (columns.any((column) => column['name'] == name)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $definition');
  }

  static Future<bool> _hasTable(DatabaseExecutor db, String table) async =>
      (await db.query(
        'sqlite_master',
        where: 'type = ? AND name = ?',
        whereArgs: ['table', table],
      )).isNotEmpty;

  static Future<void> migrateRound2(DatabaseExecutor db) async {
    for (final column in const [
      'category TEXT',
      'cup_grams REAL',
      'parent_id INTEGER REFERENCES foods(id) ON DELETE CASCADE',
      'variant TEXT',
    ]) {
      await _addColumn(db, 'foods', column);
    }
    await db.execute(
      "UPDATE foods SET name = name || ' (' || TRIM(brand) || ')' "
      "WHERE brand IS NOT NULL AND TRIM(brand) <> ''",
    );
    await db.execute('UPDATE foods SET brand = NULL');
    await _addColumn(db, 'entries', 'origin TEXT');
    await _addColumn(db, 'entries', 'origin_label TEXT');
    await db.execute(
      "UPDATE entries SET name = name || ' (' || TRIM(brand) || ')' "
      "WHERE brand IS NOT NULL AND TRIM(brand) <> ''",
    );
    await db.execute('UPDATE entries SET brand = NULL');
    await _addColumn(db, 'day_goals', 'custom INTEGER NOT NULL DEFAULT 0');
    for (final statement in _presetSchema) {
      await db.execute(statement);
    }
    if (!await _hasTable(db, 'workouts')) await db.execute(_workoutsSchema);
    await _addColumn(
      db,
      'set_logs',
      'workout_id INTEGER REFERENCES workouts(id) ON DELETE CASCADE',
    );
    if (!await _hasTable(db, 'meal_photos')) return;
    final photos = await db.query('meal_photos', columns: ['image_path']);
    await db.execute('DROP TABLE meal_photos');
    try {
      await FoodImages.directory();
      for (final row in photos) {
        await FoodImages.delete(row['image_path'] as String?);
      }
    } catch (_) {}
  }

  static Future<void> migrateFoodSnapshots(DatabaseExecutor db) async {
    await db.execute(
      "ALTER TABLE foods ADD COLUMN basis TEXT NOT NULL DEFAULT 'g'",
    );
    await db.execute('ALTER TABLE foods ADD COLUMN piece_grams REAL');
    await db.execute('ALTER TABLE foods ADD COLUMN image_path TEXT');
    await db.execute('ALTER TABLE foods ADD COLUMN micros TEXT');
    final rows = convertLegacyEntries(
      await db.query('entries'),
      await db.query('foods'),
    );
    await db.execute('DROP TABLE entries');
    await _createEntries(db);
    for (final row in rows) {
      await db.insert('entries', row);
    }
    await db.execute(_goalsSchema);
  }

  static Future<void> migrateExerciseCatalog(DatabaseExecutor db) async {
    final converted = convertLegacyTraining(
      await db.query('exercises'),
      await db.query('lift_logs'),
    );
    await db.execute('DROP TABLE lift_logs');
    await db.execute('DROP TABLE exercises');
    for (final statement in _exerciseSchema) {
      await db.execute(statement);
    }
    for (final row in converted.defs) {
      await db.insert('exercise_defs', row);
    }
    for (final row in converted.slots) {
      await db.insert('exercises', row);
    }
    for (final row in converted.logs) {
      await db.insert('set_logs', row);
    }
  }
}
