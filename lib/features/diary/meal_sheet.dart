import 'package:custom_tracker/features/diary/amount_sheet.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/diary/diary_item_tile.dart';
import 'package:custom_tracker/features/diary/text_entry_sheet.dart';
import 'package:custom_tracker/features/food_ai/estimate_page.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/features/food_search/food_search_page.dart';
import 'package:custom_tracker/features/presets/data/preset_repository.dart';
import 'package:custom_tracker/features/presets/preset_pages.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/meal_name.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';

class MealSheet extends StatefulWidget {
  const MealSheet({super.key, required this.date, required this.meal});

  final DateTime date;
  final String meal;

  @override
  State<MealSheet> createState() => _MealSheetState();
}

class _MealSheetState extends State<MealSheet> {
  static final _repository = DiaryRepository(AppDatabase.instance);
  static final _foods = FoodSearchRepository(AppDatabase.instance);

  List<DiaryItem> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    SettingsStore.instance.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    SettingsStore.instance.revision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final groups = await _repository.mealsForDay(widget.date);
    if (!mounted) return;
    final group = groups
        .where((g) => mealKey(g.name) == mealKey(widget.meal))
        .firstOrNull;
    setState(() {
      _items = group?.items ?? const [];
      _loading = false;
    });
  }

  bool get _isToday => dayStart(widget.date) == dayStart(DateTime.now());

  TimeOfDay get _defaultTime {
    if (_isToday) return TimeOfDay.now();
    final last = _items.lastOrNull?.loggedAt;
    return last == null
        ? const TimeOfDay(hour: 12, minute: 0)
        : TimeOfDay.fromDateTime(last);
  }

  DateTime _at(TimeOfDay? time) {
    final now = DateTime.now();
    if (time == null) return _isToday ? now : _at(_defaultTime);
    final day = dayStart(widget.date);
    return DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
      _isToday ? now.second : 0,
    );
  }

  Future<void> _addFood() async {
    final food = await Navigator.of(context)
        .push<Food>(MaterialPageRoute(builder: (_) => const FoodSearchPage()));
    if (food == null || food.id == null || !mounted) return;
    final variants = [food, ...await _foods.variantsOf(food.id!)];
    if (!mounted) return;

    final result = await showAmountSheet(
      context: context,
      title: food.name,
      basis: food.basis,
      per100: food.per100,
      pieceSize: food.pieceSize,
      cupGrams: food.cupGrams,
      variants: variants,
      selected: food,
      savesPieceSize: true,
      time: _defaultTime,
      action: 'Add',
    );
    if (result == null || !mounted) return;
    final chosen = result.food ?? food;

    if (result.newPieceSize != null) {
      await _foods.setPieceSize(chosen.id!, result.newPieceSize!);
    }
    await _repository.add(
      FoodEntry.ofFood(
        chosen,
        grams: result.base,
        loggedAt: _at(result.time),
        meal: widget.meal,
        enteredAmount: result.amount,
        enteredUnit: result.unit,
      ),
    );
    await _load();
  }

  Future<void> _addText() async {
    final entry = await showTextEntrySheet(context: context);
    if (entry == null || !mounted) return;
    await _repository.add(
      FoodEntry.text(
        name: entry.name,
        calories: entry.values.calories,
        protein: entry.values.protein,
        carbs: entry.values.carbs,
        fat: entry.values.fat,
        loggedAt: _at(null),
        meal: widget.meal,
      ),
    );
    await _load();
  }

  Future<void> _estimate() async {
    final logged = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EstimatePage(loggedAt: _at(null), meal: widget.meal),
      ),
    );
    if (logged != true || !mounted) return;
    await _load();
  }

  Future<void> _preset() async {
    final preset = await showPresetPicker(context);
    if (preset == null || !mounted) return;
    final logged = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PresetLogPage(
          preset: preset,
          loggedAt: _at(null),
          meal: widget.meal,
        ),
      ),
    );
    if (logged == true) await _load();
  }

  Future<void> _saveAsPreset() async {
    final items = <PresetItem>[];
    for (final item in _items) {
      if (!item.inFoods || item.foodId == null) continue;
      final food = await _foods.byId(item.foodId!);
      if (food == null) continue;
      items.add(
        PresetItem(
          food: food,
          grams: item.grams,
          enteredAmount: item.enteredAmount,
          enteredUnit: item.enteredUnit,
        ),
      );
    }
    if (!mounted) return;
    if (items.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Only foods from your database can go in a preset.'),
          ),
        );
      return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PresetEditPage(initialItems: items)),
    );
  }

  Future<void> _edit(DiaryItem item) async {
    if (item.isText) {
      final entry = await showTextEntrySheet(
        context: context,
        existing: TextEntry(name: item.name, values: item.per100),
      );
      if (entry == null || !mounted) return;
      await _repository.updateText(
        item.entryId,
        name: entry.name,
        calories: entry.values.calories,
        protein: entry.values.protein,
        carbs: entry.values.carbs,
        fat: entry.values.fat,
      );
      await _load();
      return;
    }
    final food = item.inFoods ? await _foods.byId(item.foodId!) : null;
    if (!mounted) return;
    final result = await showAmountSheet(
      context: context,
      title: item.name,
      basis: item.basis,
      per100: item.per100,
      pieceSize:
          food?.pieceSize ??
          (item.enteredUnit == AmountUnit.pieces
              ? item.grams / (item.enteredAmount ?? 1)
              : null),
      cupGrams: food?.cupGrams,
      initialAmount: item.enteredAmount ?? item.grams,
      initialUnit: item.enteredUnit,
      initialBase: item.grams,
      savesPieceSize: food != null,
      time: TimeOfDay.fromDateTime(item.loggedAt),
    );
    if (result == null || !mounted) return;
    if (result.newPieceSize != null && food != null) {
      await _foods.setPieceSize(food.id!, result.newPieceSize!);
    }
    await _repository.updateAmount(
      item.entryId,
      grams: result.base,
      enteredAmount: result.amount,
      enteredUnit: result.unit,
    );
    if (result.time != null &&
        result.time != TimeOfDay.fromDateTime(item.loggedAt)) {
      await _repository.updateTime(item.entryId, _at(result.time));
    }
    await _load();
  }

  Future<void> _remove(DiaryItem item) async {
    final restore = item.toEntry(inMeal: widget.meal);
    await _repository.remove(item.entryId);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Removed ${item.name}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await _repository.add(restore);
              await _load();
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = _items.fold<double>(0, (sum, item) => sum + item.calories);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.meal),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            onPressed: _addText,
            icon: const Icon(Icons.bolt),
            tooltip: 'Quick entry',
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'preset') _saveAsPreset();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'preset',
                enabled: _items.isNotEmpty,
                child: const Text('Save as preset'),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _estimate,
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('AI'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _preset,
                  icon: const Icon(Icons.bookmarks_outlined),
                  label: const Text('Preset'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _addFood,
                  icon: const Icon(Icons.add),
                  label: const Text('Food'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: CountUp(
                      value: total.round(),
                      suffix: ' kcal',
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                ),
                Expanded(
                  child: _items.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('🍽️', style: TextStyle(fontSize: 48)),
                              const SizedBox(height: 8),
                              Text(
                                'Nothing in this meal yet',
                                style: theme.textTheme.titleMedium,
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          itemCount: _items.length,
                          itemBuilder: (context, index) {
                            final item = _items[index];
                            return DiaryItemTile(
                              item: item,
                              onTap: () => _edit(item),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _remove(item),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
