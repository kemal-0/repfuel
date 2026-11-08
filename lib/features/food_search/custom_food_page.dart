import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/features/food_search/data/off_api.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/nutrition_limits.dart';
import 'package:flutter/material.dart';

class CustomFoodPage extends StatefulWidget {
  const CustomFoodPage({super.key, this.initialName, this.food});

  final String? initialName;
  final Food? food;

  @override
  State<CustomFoodPage> createState() => _CustomFoodPageState();
}

class _CustomFoodPageState extends State<CustomFoodPage> {
  static final _repository = FoodSearchRepository(
    const OffApi(),
    AppDatabase.instance,
  );

  final _formKey = GlobalKey<FormState>();

  late final _nameController = TextEditingController(
    text: widget.food?.name ?? widget.initialName ?? '',
  );
  late final _brandController = TextEditingController(
    text: widget.food?.brand ?? '',
  );
  late final _caloriesController = TextEditingController(
    text: _initial(widget.food?.caloriesPer100g),
  );
  late final _proteinController = TextEditingController(
    text: _initial(widget.food?.proteinPer100g),
  );
  late final _carbsController = TextEditingController(
    text: _initial(widget.food?.carbsPer100g),
  );
  late final _fatController = TextEditingController(
    text: _initial(widget.food?.fatPer100g),
  );

  static String _initial(double? value) {
    if (value == null || value == 0) return '';
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toString();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    super.dispose();
  }

  double _parse(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.')) ?? 0;

  void _convertFromKilojoules() {
    final value = _parse(_caloriesController);
    if (value <= 0) return;
    setState(() {
      _caloriesController.text = kilojoulesToKilocalories(
        value,
      ).round().toString();
    });
    _formKey.currentState?.validate();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final brand = _brandController.text.trim();
    final existing = widget.food;
    final saved = await _repository.saveCustom(
      Food(
        id: existing?.id,
        name: _nameController.text.trim(),
        brand: brand.isEmpty ? null : brand,
        barcode: existing?.barcode,
        imageUrl: existing?.imageUrl,
        caloriesPer100g: _parse(_caloriesController),
        proteinPer100g: _parse(_proteinController),
        carbsPer100g: _parse(_carbsController),
        fatPer100g: _parse(_fatController),
        source: existing?.source ?? FoodSource.user,
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.food != null;
    final current = _parse(_caloriesController);
    final suspicious = isImplausibleEnergy(current);

    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit food' : 'Custom food')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(onPressed: _save, child: const Text('Save')),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameController,
              autofocus: !editing,
              keyboardType: TextInputType.text,
              decoration: const InputDecoration(
                labelText: 'Name',
                border: OutlineInputBorder(),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Name is required'
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _brandController,
              keyboardType: TextInputType.text,
              decoration: const InputDecoration(
                labelText: 'Brand (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            Text('Nutrition per 100 g', style: theme.textTheme.titleSmall),
            const SizedBox(height: 12),
            TextFormField(
              controller: _caloriesController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Calories',
                suffixText: 'kcal',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final parsed = double.tryParse(
                  (value ?? '').trim().replaceAll(',', '.'),
                );
                if (parsed == null || parsed <= 0) {
                  return 'Calories are required';
                }
                if (isImplausibleEnergy(parsed)) {
                  return 'Above ${maxCaloriesPer100g.round()} kcal per 100 g '
                      'is impossible - pure fat is 900';
                }
                return null;
              },
            ),
            if (suspicious) ...[
              const SizedBox(height: 8),
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'That is almost certainly kilojoules, not calories.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _convertFromKilojoules,
                        child: Text(
                          'Convert to '
                          '${kilojoulesToKilocalories(current).round()} kcal',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _MacroField(
                    controller: _proteinController,
                    label: 'Protein',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MacroField(
                    controller: _carbsController,
                    label: 'Carbs',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MacroField(controller: _fatController, label: 'Fat'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MacroField extends StatelessWidget {
  const _MacroField({required this.controller, required this.label});

  final TextEditingController controller;
  final String label;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        suffixText: 'g',
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }
}
