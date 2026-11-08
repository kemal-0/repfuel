import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/food_search/food_search_page.dart';
import 'package:custom_tracker/features/photo_meal/photo_meal_page.dart';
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

  List<DiaryItem> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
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

    final grams = await _askGrams(food.name, 100);
    if (grams == null || !mounted) return;

    await _repository.add(
      FoodEntry.food(
        foodId: food.id!,
        grams: grams,
        loggedAt: _timestamp(),
        meal: widget.meal,
      ),
    );
    await _load();
  }

  Future<void> _addPhoto() async {
    final logged = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PhotoMealPage(date: widget.date, meal: widget.meal),
      ),
    );
    if (logged != true || !mounted) return;
    await _load();
  }

  Future<void> _editGrams(DiaryItem item) async {
    final grams = await _askGrams(item.name, item.grams);
    if (grams == null || !mounted) return;
    await _repository.updateGrams(item.entryId, grams);
    await _load();
  }

  Future<void> _remove(DiaryItem item) async {
    final restore = FoodEntry(
      foodId: item.foodId,
      meal: widget.meal,
      grams: item.grams,
      loggedAt: item.loggedAt,
      adHocName: item.adHocName,
      adHocCaloriesPer100g: item.adHocCaloriesPer100g,
      adHocProteinPer100g: item.adHocProteinPer100g,
      adHocCarbsPer100g: item.adHocCarbsPer100g,
      adHocFatPer100g: item.adHocFatPer100g,
    );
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

  Future<double?> _askGrams(String title, double initial) {
    final controller = TextEditingController(text: initial.round().toString());
    return showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Grams', suffixText: 'g'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final grams = double.tryParse(
                controller.text.replaceAll(',', '.'),
              );
              if (grams == null || grams <= 0) return;
              Navigator.of(context).pop(grams);
            },
            child: const Text('OK'),
          ),
        ],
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
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _addPhoto,
                    icon: const Icon(Icons.photo_camera),
                    label: const Text('Photo'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _addFood,
                    icon: const Icon(Icons.add),
                    label: const Text('Add food'),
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
                                subtitle: Text(_subtitle(item)),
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
                                onTap: () => _editGrams(item),
                              );
                            },
                          ),
                  ),
                ],
              ),
    );
  }

  String _subtitle(DiaryItem item) {
    final parts = <String>[
      '${item.grams.round()} g',
      if (item.isAdHoc)
        'AI estimate'
      else if (item.isCustom)
        'My food'
      else if (item.brand != null)
        item.brand!,
    ];
    return parts.join(' · ');
  }
}
