import 'package:custom_tracker/features/food_ai/food_assistant_page.dart';
import 'package:custom_tracker/features/food_search/custom_food_page.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/nutrition_limits.dart';
import 'package:custom_tracker/shared/widgets/food_thumb.dart';
import 'package:flutter/material.dart';

class FoodsPage extends StatefulWidget {
  const FoodsPage({super.key});

  @override
  State<FoodsPage> createState() => _FoodsPageState();
}

class _FoodsPageState extends State<FoodsPage> {
  static final _repository = FoodSearchRepository(AppDatabase.instance);

  final _filter = TextEditingController();

  List<Food> _foods = const [];
  Map<int, int> _eaten = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final foods = await _repository.rootFoods();
    final eaten = await _repository.timesEatenAll();
    if (!mounted) return;
    setState(() {
      _foods = foods;
      _eaten = eaten;
      _loading = false;
    });
  }

  Future<void> _edit(Food food) async {
    final updated = await Navigator.of(context).push<Food>(
      MaterialPageRoute(builder: (_) => CustomFoodPage(food: food)),
    );
    if (updated == null || !mounted) return;
    await _load();
  }

  Future<void> _add() async {
    final created = await Navigator.of(context).push<Food>(
      MaterialPageRoute(builder: (_) => const CustomFoodPage()),
    );
    if (created == null || !mounted) return;
    await _load();
  }

  Future<void> _openAssistant() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const FoodAssistantPage()),
    );
    if (changed == true && mounted) await _load();
  }

  Future<void> _delete(Food food) async {
    final count = await _repository.timesEaten(food.id!);
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${food.name}?'),
        content: Text(
          count == 0
              ? 'This food is not used in any entry.'
              : 'This food is used in $count '
                    '${count == 1 ? 'entry' : 'entries'}. '
                    'They stay in your diary with the numbers they were logged with.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await _repository.deleteFood(food.id!);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final needle = _filter.text.trim().toLowerCase();
    final visible = needle.isEmpty
        ? _foods
        : _foods
              .where((food) => food.name.toLowerCase().contains(needle))
              .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('My food database'),
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_awesome_outlined),
            tooltip: 'Ask about my foods',
            onPressed: _openAssistant,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Add food'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    controller: _filter,
                    keyboardType: TextInputType.text,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Filter',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                Expanded(
                  child: visible.isEmpty
                      ? const Center(child: Text('No foods yet'))
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 96),
                          itemCount: visible.length,
                          itemBuilder: (context, index) {
                            final food = visible[index];
                            final bad = isImplausibleEnergy(
                              food.caloriesPer100g,
                            );
                            final eaten = _eaten[food.id] ?? 0;
                            return ListTile(
                              leading: FoodThumb(food: food),
                              title: Text(food.name),
                              subtitle: Text(
                                '${food.caloriesPer100g.round()} kcal / 100 ${food.basis.label}'
                                ' · eaten ${eaten}x'
                                '${bad ? '  ·  looks wrong' : ''}',
                                style: bad
                                    ? TextStyle(color: theme.colorScheme.error)
                                    : null,
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _delete(food),
                              ),
                              onTap: () => _edit(food),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
