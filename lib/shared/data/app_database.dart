import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const _fileName = 'calory_tracker.db';
  static const _version = 5;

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
        fat_per_100g REAL NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE entries (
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
      CREATE TABLE weights (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        day TEXT NOT NULL UNIQUE,
        kg REAL NOT NULL,
        logged_at INTEGER NOT NULL
      )
    ''');

    await db.execute('CREATE INDEX idx_entries_day ON entries(day)');
    await db.execute('CREATE UNIQUE INDEX idx_foods_barcode ON foods(barcode)');
    await db.execute('CREATE INDEX idx_weights_day ON weights(day)');
    await _createTraining(db);
  }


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
    '''
      CREATE TABLE exercises (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        day_id INTEGER NOT NULL REFERENCES program_days(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        sets INTEGER NOT NULL DEFAULT 3,
        reps INTEGER NOT NULL DEFAULT 8,
        position INTEGER NOT NULL DEFAULT 0
      )
    ''',
    '''
      CREATE TABLE lift_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        exercise_id INTEGER NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
        kg REAL NOT NULL,
        day TEXT NOT NULL,
        logged_at INTEGER NOT NULL
      )
    ''',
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
    'CREATE INDEX idx_lift_logs_exercise ON lift_logs(exercise_id, day)',
    'CREATE INDEX idx_measurements_type ON measurements(type_id, day)',
  ];

  static const _defaultDays = [
    'Push', 'Pull', 'Legs', 'Push', 'Pull', 'Legs', '',
  ];

  static const _defaultMeasurements = [
    'Waist', 'Chest', 'Shoulders', 'Upper arm', 'Thigh', 'Hips', 'Neck',
  ];

  Future<void> _createTraining(DatabaseExecutor db) async {
    for (final statement in _trainingSchema) {
      await db.execute(statement);
    }
    await db.insert('program', {
      'id': 1,
      'name': 'My split',
      'end_date': null,
    });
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
    }
  }
}
