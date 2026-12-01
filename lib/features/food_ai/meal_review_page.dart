import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/features/food_ai/data/food_ai_repository.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/food_category.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';

enum ReviewOutcome { logged, refine }

class MealReviewPage extends StatefulWidget {
  const MealReviewPage({
    super.key,
    required this.items,
    required this.loggedAt,
    required this.meal,
    this.skipped = const [],
  });

  final List<MealDraftItem> items;
  final List<String> skipped;
  final DateTime loggedAt;
  final String meal;

  @override
  State<MealReviewPage> createState() => _MealReviewPageState();
}

class _MealReviewPageState extends State<MealReviewPage> {
  static final _repository = FoodAiRepository(AppDatabase.instance);

  late final List<MealDraftItem> _items = [...widget.items];
  bool _saving = false;
  bool _done = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    await atLeast(
      _repository.logMeal(_items, loggedAt: widget.loggedAt, meal: widget.meal),
    );
    if (!mounted) return;
    _done = true;
    Navigator.of(context).pop(ReviewOutcome.logged);
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard this meal?'),
        content: const Text('Nothing has been logged yet.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep reviewing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      _done = true;
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _items.fold<double>(0, (sum, item) => sum + item.calories);
    final offset = widget.skipped.isEmpty ? 0 : 1;

    return PopScope(
      canPop: _done || _items.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Check before logging'),
          actions: [
            TextButton.icon(
              onPressed: () {
                _done = true;
                Navigator.of(context).pop(ReviewOutcome.refine);
              },
              icon: const Icon(Icons.edit_note),
              label: const Text('Clarify'),
            ),
          ],
        ),
        bottomNavigationBar: _items.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    16 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: FilledButton.icon(
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
                    onPressed:
                        _saving ||
                            _items.any(
                              (item) =>
                                  item.name.trim().isEmpty || item.base <= 0,
                            )
                        ? null
                        : _save,
                    label: Text('Log ${total.round()} kcal'),
                  ),
                ),
              ),
        body: _items.isEmpty
            ? const Center(child: Text('Nothing left to log'))
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _items.length + offset,
                itemBuilder: (context, index) {
                  if (index < offset) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Could not estimate ${widget.skipped.join(', ')}. '
                        'Add them yourself after logging.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    );
                  }
                  final item = _items[index - offset];
                  return _ItemCard(
                    key: ObjectKey(item),
                    item: item,
                    onChanged: () => setState(() {}),
                    onRemove: () => setState(() => _items.remove(item)),
                  );
                },
              ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    super.key,
    required this.item,
    required this.onChanged,
    required this.onRemove,
  });

  final MealDraftItem item;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  void _setPer100({
    double? calories,
    double? protein,
    double? carbs,
    double? fat,
  }) {
    item.per100 = Per100(
      calories: calories ?? item.per100.calories,
      protein: protein ?? item.per100.protein,
      carbs: carbs ?? item.per100.carbs,
      fat: fat ?? item.per100.fat,
    );
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unit = item.basis.label;
    double part(double per) => per * item.base / 100;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                PopupMenuButton<FoodCategory>(
                  tooltip: 'Category',
                  enabled: !item.isMatched,
                  initialValue: item.category,
                  onSelected: (category) {
                    item.category = category;
                    onChanged();
                  },
                  itemBuilder: (_) => [
                    for (final category in FoodCategory.values)
                      PopupMenuItem(
                        value: category,
                        child: Text('${category.emoji}  ${category.label}'),
                      ),
                  ],
                  child: EmojiBadge(
                    (item.category ?? FoodCategory.other).emoji,
                    size: 40,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: item.isMatched
                      ? Text(item.name, style: theme.textTheme.titleSmall)
                      : TextFormField(
                          initialValue: item.name,
                          decoration: const InputDecoration(
                            labelText: 'Food',
                            isDense: true,
                          ),
                          onChanged: (value) {
                            item.name = value;
                            onChanged();
                          },
                        ),
                ),
                IconButton(
                  onPressed: onRemove,
                  icon: const Icon(Icons.close),
                  tooltip: 'Remove',
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (item.isMatched)
                    const TagChip('My food', icon: Icons.bookmark)
                  else
                    TagChip(
                      'AI estimate',
                      icon: Icons.auto_awesome,
                      color: theme.colorScheme.tertiary,
                    ),
                  if (item.note != null)
                    TagChip(
                      item.note!,
                      icon: Icons.help_outline,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    label: 'Amount ($unit)',
                    value: item.base,
                    onChanged: (value) {
                      item.base = value;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: item.isMatched
                      ? Text(
                          'From your foods',
                          style: theme.textTheme.bodySmall,
                        )
                      : _NumberField(
                          label: 'kcal / 100 $unit',
                          value: item.per100.calories,
                          onChanged: (value) => _setPer100(calories: value),
                        ),
                ),
              ],
            ),
            if (!item.isMatched) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _NumberField(
                      label: 'Protein',
                      value: item.per100.protein,
                      onChanged: (value) => _setPer100(protein: value),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _NumberField(
                      label: 'Carbs',
                      value: item.per100.carbs,
                      onChanged: (value) => _setPer100(carbs: value),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _NumberField(
                      label: 'Fat',
                      value: item.per100.fat,
                      onChanged: (value) => _setPer100(fat: value),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Add to my foods'),
                subtitle: const Text('Off logs it once'),
                value: item.addToFoods,
                onChanged: (value) {
                  item.addToFoods = value;
                  onChanged();
                },
              ),
            ],
            const SizedBox(height: 8),
            Text(
              '${item.calories.round()} kcal  ·  '
              'P ${part(item.per100.protein).round()} g  ·  '
              'C ${part(item.per100.carbs).round()} g  ·  '
              'F ${part(item.per100.fat).round()} g',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value == value.roundToDouble()
          ? value.round().toString()
          : value.toStringAsFixed(1),
      decoration: InputDecoration(labelText: label, isDense: true),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (text) {
        final parsed = double.tryParse(text.replaceAll(',', '.'));
        if (parsed != null && parsed >= 0) onChanged(parsed);
      },
    );
  }
}
