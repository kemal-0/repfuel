import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';

class PresetItem {
  PresetItem({
    this.id,
    required this.food,
    required this.grams,
    this.enteredAmount,
    this.enteredUnit,
  });

  final int? id;
  Food food;
  double grams;
  double? enteredAmount;
  AmountUnit? enteredUnit;

  double get calories => food.caloriesPer100g * grams / 100;

  String get amountLabel {
    final unit = enteredUnit;
    final amount = enteredAmount;
    final base = '${grams.round()} ${food.basis.label}';
    if (unit == null ||
        amount == null ||
        unit == AmountUnit.grams ||
        unit == AmountUnit.millilitres) {
      return base;
    }
    final shown = amount == amount.roundToDouble()
        ? amount.round().toString()
        : amount.toStringAsFixed(1);
    return '$shown ${unit.label} · $base';
  }
}

class Preset {
  Preset({
    this.id,
    required this.name,
    this.imagePath,
    List<PresetItem>? items,
  }) : items = items ?? [];

  final int? id;
  String name;
  String? imagePath;
  final List<PresetItem> items;

  double get calories => items.fold(0, (sum, item) => sum + item.calories);
}

class PresetRepository {
  const PresetRepository(this._source);

  final AppDatabase _source;

  Future<List<Preset>> all() async {
    final db = await _source.database;
    final presets = await db.query('presets', orderBy: 'position, id');
    final items = await db.rawQuery('''
      SELECT i.*, f.id AS f_id, f.name AS f_name, f.calories_per_100g,
             f.protein_per_100g, f.carbs_per_100g, f.fat_per_100g, f.basis,
             f.piece_grams, f.image_path AS f_image, f.micros, f.category,
             f.cup_grams, f.parent_id, f.variant, f.source
      FROM preset_items i JOIN foods f ON f.id = i.food_id
      ORDER BY i.position, i.id
    ''');
    final byPreset = <int, List<PresetItem>>{};
    for (final row in items) {
      final food = Food.fromMap({
        ...row,
        'id': row['f_id'],
        'name': row['f_name'],
        'image_path': row['f_image'],
      });
      (byPreset[row['preset_id'] as int] ??= []).add(
        PresetItem(
          id: row['id'] as int,
          food: food,
          grams: (row['grams'] as num).toDouble(),
          enteredAmount: (row['entered_amount'] as num?)?.toDouble(),
          enteredUnit: AmountUnit.parse(row['entered_unit']),
        ),
      );
    }
    return [
      for (final row in presets)
        Preset(
          id: row['id'] as int,
          name: row['name'] as String,
          imagePath: row['image_path'] as String?,
          items: byPreset[row['id']] ?? [],
        ),
    ];
  }

  Future<int> save(Preset preset) async {
    final db = await _source.database;
    return db.transaction((txn) async {
      final row = {'name': preset.name.trim(), 'image_path': preset.imagePath};
      int id;
      if (preset.id == null) {
        final count = await txn.rawQuery('SELECT COUNT(*) AS n FROM presets');
        id = await txn.insert('presets', {
          ...row,
          'position': count.first['n'] as int? ?? 0,
        });
      } else {
        id = preset.id!;
        await txn.update('presets', row, where: 'id = ?', whereArgs: [id]);
        await txn.delete(
          'preset_items',
          where: 'preset_id = ?',
          whereArgs: [id],
        );
      }
      for (var i = 0; i < preset.items.length; i++) {
        final item = preset.items[i];
        await txn.insert('preset_items', {
          'preset_id': id,
          'food_id': item.food.id,
          'grams': item.grams,
          'entered_amount': item.enteredAmount,
          'entered_unit': item.enteredUnit?.name,
          'position': i,
        });
      }
      return id;
    });
  }

  Future<void> delete(Preset preset) async {
    if (preset.id == null) return;
    final db = await _source.database;
    await db.delete('presets', where: 'id = ?', whereArgs: [preset.id]);
    await FoodImages.delete(preset.imagePath);
  }

  Future<void> log(
    Preset preset,
    List<PresetItem> items, {
    required DateTime loggedAt,
    required String meal,
  }) async {
    await DiaryRepository(_source).addAll([
      for (final item in items)
        FoodEntry.ofFood(
          item.food,
          grams: item.grams,
          loggedAt: loggedAt,
          meal: meal,
          enteredAmount: item.enteredAmount,
          enteredUnit: item.enteredUnit,
          origin: EntryOrigin.preset,
          originLabel: preset.name,
        ),
    ]);
  }
}
