import 'package:custom_tracker/features/food_search/custom_food_page.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/widgets/food_thumb.dart';
import 'package:flutter/material.dart';

class FoodSearchPage extends StatefulWidget {
  const FoodSearchPage({super.key});

  @override
  State<FoodSearchPage> createState() => _FoodSearchPageState();
}

class _FoodSearchPageState extends State<FoodSearchPage> {
  static final _repository = FoodSearchRepository(AppDatabase.instance);

  final _controller = TextEditingController();

  List<Food> _results = const [];
  List<Food> _recent = const [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final recent = await _repository.recent();
    if (!mounted) return;
    setState(() => _recent = recent);
  }

  Future<void> _onQueryChanged(String value) async {
    final query = value.trim();
    if (query.isEmpty) {
      setState(() => _results = const []);
      return;
    }
    final results = await _repository.searchLocal(query);
    if (!mounted) return;
    setState(() => _results = results);
  }

  Future<void> _createCustom() async {
    final food = await Navigator.of(context).push<Food>(
      MaterialPageRoute(
        builder: (_) => CustomFoodPage(initialName: _controller.text.trim()),
      ),
    );
    if (food == null || !mounted) return;
    Navigator.of(context).pop(food);
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim();
    final showing = query.isEmpty ? _recent : _results;
    final heading = query.isEmpty ? 'Recent' : 'My foods';

    return Scaffold(
      appBar: AppBar(title: const Text('Add food')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: FilledButton.icon(
            onPressed: _createCustom,
            icon: const Icon(Icons.add),
            label: const Text('Create your own food'),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _controller,
              onChanged: _onQueryChanged,
              autofocus: true,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Search your foods',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: showing.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        query.isEmpty
                            ? 'Search your foods or create a new one'
                            : 'No match. Create it as your own food.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView(
                    children: [
                      _SectionHeader(heading),
                      ...showing.map(
                        (food) => _FoodTile(food: food, onTap: _select),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _select(Food food) async {
    final stored = food.id != null ? food : await _repository.cache(food);
    if (!mounted) return;
    Navigator.of(context).pop(stored);
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _FoodTile extends StatelessWidget {
  const _FoodTile({required this.food, required this.onTap});

  final Food food;
  final ValueChanged<Food> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = food.source.label;

    return ListTile(
      leading: FoodThumb(food: food),
      title: Row(
        children: [
          Flexible(child: Text(food.name, overflow: TextOverflow.ellipsis)),
          if (label != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        '${food.brand ?? 'No brand'} · '
        '${food.caloriesPer100g.round()} kcal / 100 ${food.basis.label}',
      ),
      onTap: () => onTap(food),
    );
  }
}
