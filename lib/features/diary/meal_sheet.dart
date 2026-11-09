import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/diary/amount_sheet.dart';
import 'package:custom_tracker/features/diary/text_entry_sheet.dart';
import 'package:custom_tracker/features/food_ai/describe_meal_page.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/features/food_search/food_search_page.dart';
import 'package:custom_tracker/features/diary/meal_photo_capture.dart';
import 'package:custom_tracker/features/diary/meal_photo_strip.dart';
import 'package:custom_tracker/features/photo_meal/photo_meal_page.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/meal_name.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';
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
  List<MealPhoto> _photos = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final groups = await _repository.mealsForDay(widget.date);
    final photos = await _repository.photosForDay(widget.date);
    if (!mounted) return;
    final group = groups
        .where((g) => mealKey(g.name) == mealKey(widget.meal))
        .firstOrNull;
    setState(() {
      _items = group?.items ?? const [];
      _photos = photos[mealKey(widget.meal)] ?? const [];
      _loading = false;
    });
  }

  DateTime _timestamp() {
    final now = DateTime.now();
    return dayStart(widget.date) == dayStart(now)
        ? now
        : widget.date.add(const Duration(hours: 12));
  }

  Future<void> _addFood() async {
    final food = await Navigator.of(context).push<Food>(
      MaterialPageRoute(builder: (_) => const FoodSearchPage()),
    );
    if (food == null || food.id == null || !mounted) return;

    final result = await showAmountSheet(
      context: context,
      title: food.name,
      basis: food.basis,
      per100: food.per100,
      pieceSize: food.pieceSize,
    );
    if (result == null || !mounted) return;

    if (result.newPieceSize != null) {
      await _foods.setPieceSize(food.id!, result.newPieceSize!);
    }
    await _repository.add(
      FoodEntry.ofFood(
        food,
        grams: result.base,
        loggedAt: _timestamp(),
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
        loggedAt: _timestamp(),
        meal: widget.meal,
      ),
    );
    await _load();
  }

  Future<void> _describe() async {
    final logged = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            DescribeMealPage(loggedAt: _timestamp(), meal: widget.meal),
      ),
    );
    if (logged != true || !mounted) return;
    await _load();
  }

  Future<void> _choosePhoto() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Add a photo to this meal'),
              subtitle: const Text('Stays on your phone'),
              onTap: () => Navigator.of(context).pop('attach'),
            ),
            ListTile(
              leading: const Icon(Icons.auto_awesome_outlined),
              title: const Text('Estimate food from a photo'),
              subtitle: const Text('Sends the photo to AI'),
              onTap: () => Navigator.of(context).pop('estimate'),
            ),
          ],
        ),
      ),
    );
    if (choice == 'attach') await _takePhoto();
    if (choice == 'estimate') await _estimateFromPhoto();
  }

  Future<void> _estimateFromPhoto() async {
    final logged = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PhotoMealPage(date: widget.date, meal: widget.meal),
      ),
    );
    if (logged != true || !mounted) return;
    await _load();
  }

  Future<void> _takePhoto() async {
    try {
      if (!await MealPhotoCapture.take(widget.date, widget.meal)) return;
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the camera.')),
      );
      return;
    }
    await _load();
  }

  Future<void> _deletePhoto(MealPhoto photo) async {
    await _repository.removeMealPhoto(photo);
    await _load();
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
    } else {
      final result = await showAmountSheet(
        context: context,
        title: item.name,
        basis: item.basis,
        per100: item.per100,
        pieceSize: item.enteredUnit == AmountUnit.pieces
            ? item.grams / (item.enteredAmount ?? 1)
            : null,
        initialAmount: item.enteredAmount ?? item.grams,
        initialUnit: item.enteredUnit,
      );
      if (result == null || !mounted) return;
      await _repository.updateAmount(
        item.entryId,
        grams: result.base,
        enteredAmount: result.amount,
        enteredUnit: result.unit,
      );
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
          actions: [
            IconButton(
              onPressed: _addText,
              icon: const Icon(Icons.bolt),
              tooltip: 'Quick entry',
            ),
          ],
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _choosePhoto,
                    icon: const Icon(Icons.photo_camera),
                    label: const Text('Photo'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _describe,
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Describe'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _addFood,
                    icon: const Icon(Icons.add),
                    label: const Text('Add'),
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
                  if (_photos.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: MealPhotoStrip(
                        photos: _photos,
                        onDelete: _deletePhoto,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${total.round()} kcal',
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _items.isEmpty
                        ? const Center(child: Text('Nothing in this meal yet'))
                        : ListView.builder(
                            itemCount: _items.length,
                            itemBuilder: (context, index) {
                              final item = _items[index];
                              return ListTile(
                                title: Text(item.name),
                                subtitle: Text(item.detail),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('${item.calories.round()} kcal'),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () => _remove(item),
                                    ),
                                  ],
                                ),
                                onTap: () => _edit(item),
                              );
                            },
                          ),
                  ),
                ],
              ),
    );
  }
}
