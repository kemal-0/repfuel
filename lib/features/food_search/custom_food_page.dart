import 'dart:io';

import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/food_category.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/nutrition_limits.dart';
import 'package:custom_tracker/shared/widgets/food_thumb.dart';
import 'package:custom_tracker/shared/widgets/image_source_sheet.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';

class CustomFoodPage extends StatefulWidget {
  const CustomFoodPage({super.key, this.initialName, this.food});

  final String? initialName;
  final Food? food;

  @override
  State<CustomFoodPage> createState() => _CustomFoodPageState();
}

class _VariantDraft {
  _VariantDraft({
    this.id,
    required this.label,
    required this.per100,
    this.micros,
  });

  final int? id;
  String label;
  Per100 per100;
  Map<String, double>? micros;
}

class _CustomFoodPageState extends State<CustomFoodPage> {
  static final _repository = FoodSearchRepository(AppDatabase.instance);

  final _formKey = GlobalKey<FormState>();

  late final _nameController = TextEditingController(
    text: widget.food?.name ?? widget.initialName ?? '',
  );
  late final _variantController = TextEditingController(
    text: widget.food?.variant ?? '',
  );
  final _referenceController = TextEditingController(text: '100');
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
  late final _pieceController = TextEditingController(
    text: _initial(widget.food?.pieceSize),
  );
  late final _cupController = TextEditingController(
    text: _initial(widget.food?.cupGrams),
  );
  late final Map<String, TextEditingController> _micros = {
    for (final key in microKeys)
      key: TextEditingController(text: _initial(widget.food?.micros?[key])),
  };

  late FoodBasis _basis = widget.food?.basis ?? FoodBasis.grams;
  late FoodCategory? _category = widget.food?.category;
  late String? _imagePath = widget.food?.imagePath;
  late String? _imageUrl = widget.food?.imageUrl;
  final _variants = <_VariantDraft>[];
  final _removedVariants = <int>[];
  int? _timesEaten;
  bool _filling = false;
  String _baseline = '';
  bool _dirty = false;

  static String _initial(double? value) {
    if (value == null || value == 0) return '';
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toStringAsFixed(1);
  }

  List<TextEditingController> get _controllers => [
    _nameController,
    _variantController,
    _referenceController,
    _caloriesController,
    _proteinController,
    _carbsController,
    _fatController,
    _pieceController,
    _cupController,
    ..._micros.values,
  ];

  String get _signature => [
    for (final controller in _controllers) controller.text,
    _basis.name,
    _category?.name ?? '',
    _imagePath ?? '',
    _imageUrl ?? '',
    for (final variant in _variants)
      '${variant.label}${variant.per100.calories}${variant.per100.protein}'
          '${variant.per100.carbs}${variant.per100.fat}',
    _removedVariants.length,
  ].join('\n');

  void _onEdit() {
    final dirty = _signature != _baseline;
    if (dirty != _dirty) setState(() => _dirty = dirty);
  }

  @override
  void initState() {
    super.initState();
    _baseline = _signature;
    for (final controller in _controllers) {
      controller.addListener(_onEdit);
    }
    _loadExtras();
  }

  Future<void> _loadExtras() async {
    final food = widget.food;
    if (food?.id == null) return;
    final variants = await _repository.variantsOf(food!.id!);
    final eaten = await _repository.timesEaten(food.id!);
    if (!mounted) return;
    setState(() {
      _timesEaten = eaten;
      _variants.addAll([
        for (final variant in variants)
          _VariantDraft(
            id: variant.id,
            label: variant.variant ?? '',
            per100: variant.per100,
            micros: variant.micros,
          ),
      ]);
      _baseline = _signature;
    });
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  double _parse(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.')) ?? 0;

  double get _reference {
    final value = _parse(_referenceController);
    return value <= 0 ? 100 : value;
  }

  double _per100(TextEditingController controller) =>
      per100From(_parse(controller), _reference);

  void _convertFromKilojoules() {
    final value = _parse(_caloriesController);
    if (value <= 0) return;
    setState(() {
      _caloriesController.text = kilojoulesToKilocalories(value)
          .round()
          .toString();
    });
    _formKey.currentState?.validate();
  }

  Future<void> _pickImage() async {
    final name = await pickFoodImage(
      context,
      query: _nameController.text,
      removable: _imagePath != null || _imageUrl != null,
    );
    if (name == null || !mounted) return;
    setState(() {
      _imagePath = name == removedPhoto ? null : name;
      if (name == removedPhoto) _imageUrl = null;
    });
    _onEdit();
  }

  Future<void> _pickCategory() async {
    final picked = await showModalBottomSheet<FoodCategory>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in FoodCategory.values)
                ChoiceChip(
                  label: Text('${category.emoji} ${category.label}'),
                  selected: _category == category,
                  showCheckmark: false,
                  onSelected: (_) => Navigator.of(context).pop(category),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _category = picked);
    _onEdit();
  }

  Future<void> _fillWithAi() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _toast('Type a name first.');
      return;
    }
    setState(() => _filling = true);
    try {
      final file = FoodImages.file(_imagePath);
      final photo = file != null && await file.exists()
          ? AiImage(bytes: await file.readAsBytes(), mimeType: 'image/jpeg')
          : null;
      final fill = await const FoodAi().fillFood(name: name, photo: photo);
      if (!mounted) return;
      String text(double value) => _initial(value);
      setState(() {
        _referenceController.text = '100';
        _basis = fill.basis;
        _caloriesController.text = text(fill.per100.calories);
        _proteinController.text = text(fill.per100.protein);
        _carbsController.text = text(fill.per100.carbs);
        _fatController.text = text(fill.per100.fat);
        _category = fill.category ?? _category;
        if (fill.cupGrams != null) _cupController.text = text(fill.cupGrams!);
        if (fill.pieceGrams != null && _pieceController.text.isEmpty) {
          _pieceController.text = text(fill.pieceGrams!);
        }
        for (final key in microKeys) {
          final value = fill.micros?[key];
          if (value != null) _micros[key]!.text = text(value);
        }
        _filling = false;
      });
      _onEdit();
      _formKey.currentState?.validate();
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() => _filling = false);
      if (e is! AiCancelled) _toast(e.message);
    }
  }

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  Map<String, double>? get _microValues {
    final values = {
      for (final entry in _micros.entries)
        if (_parse(entry.value) > 0)
          entry.key: per100From(_parse(entry.value), _reference),
    };
    return values.isEmpty ? null : values;
  }

  Future<void> _editVariant([_VariantDraft? variant]) async {
    final result = await showModalBottomSheet<_VariantDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _VariantSheet(
        variant: variant,
        unit: _basis.label,
        foodName: _nameController.text.trim(),
      ),
    );
    if (result == null) return;
    setState(() {
      if (variant == null) {
        _variants.add(result);
      } else {
        variant
          ..label = result.label
          ..per100 = result.per100;
      }
    });
    _onEdit();
  }

  void _removeVariant(_VariantDraft variant) {
    setState(() {
      _variants.remove(variant);
      if (variant.id != null) _removedVariants.add(variant.id!);
    });
    _onEdit();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final existing = widget.food;
    final piece = _parse(_pieceController);
    final cup = _parse(_cupController);
    final variant = _variantController.text.trim();
    final food = Food(
      id: existing?.id,
      name: _nameController.text.trim(),
      barcode: existing?.barcode,
      imageUrl: _imageUrl,
      imagePath: _imagePath,
      caloriesPer100g: _per100(_caloriesController),
      proteinPer100g: _per100(_proteinController),
      carbsPer100g: _per100(_carbsController),
      fatPer100g: _per100(_fatController),
      source: FoodSource.user,
      basis: _basis,
      pieceSize: piece > 0 ? piece : null,
      cupGrams: cup > 0 && _basis == FoodBasis.grams ? cup : null,
      micros: _microValues,
      category: _category,
      variant: variant.isEmpty ? null : variant,
    );
    final saved = await _repository.saveCustom(food);
    if (existing?.imagePath != _imagePath) {
      await FoodImages.delete(existing?.imagePath);
    }
    if (_variants.isNotEmpty || _removedVariants.isNotEmpty) {
      await _repository.saveVariants(saved, [
        for (final draft in _variants)
          Food(
            id: draft.id,
            name: saved.name,
            caloriesPer100g: draft.per100.calories,
            proteinPer100g: draft.per100.protein,
            carbsPer100g: draft.per100.carbs,
            fatPer100g: draft.per100.fat,
            micros: draft.micros,
            variant: draft.label,
          ),
      ], removed: _removedVariants);
    }
    if (existing != null && _macrosChanged(existing, food)) {
      await _offerCorrection(food);
    }
    SettingsStore.instance.notifyChanged();
    if (!mounted) return;
    _dirty = false;
    Navigator.of(context).pop(saved);
  }

  static bool _macrosChanged(Food a, Food b) =>
      a.caloriesPer100g != b.caloriesPer100g ||
      a.proteinPer100g != b.proteinPer100g ||
      a.carbsPer100g != b.carbsPer100g ||
      a.fatPer100g != b.fatPer100g ||
      a.displayName != b.displayName;

  Future<void> _offerCorrection(Food food) async {
    final count = await _repository.entryCountFor(food.id!);
    if (count == 0 || !mounted) return;
    final apply = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Fix past entries too?'),
        content: Text(
          'This food is in $count logged '
          '${count == 1 ? 'entry' : 'entries'}. If the old numbers were '
          'wrong, apply the correction to them. Otherwise only new entries '
          'use these numbers.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('New entries only'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Apply to past'),
          ),
        ],
      ),
    );
    if (apply == true) await _repository.applyCorrection(food);
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('This food has not been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _confirmLeave();
    },
    child: _buildForm(context),
  );

  Widget _buildForm(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.food != null;
    final current = _per100(_caloriesController);
    final suspicious = isImplausibleEnergy(current);
    final file = FoodImages.file(_imagePath);

    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit food' : 'New food')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: FilledButton(onPressed: _save, child: const Text('Save')),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: _pickImage,
                  child: file != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Image.file(
                            File(file.path),
                            key: ValueKey(_imagePath),
                            width: 88,
                            height: 88,
                            fit: BoxFit.cover,
                          ),
                        )
                      : FoodThumb.image(
                          imagePath: null,
                          imageUrl: _imageUrl,
                          category: _category,
                          size: 88,
                        ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_timesEaten != null)
                        Text(
                          _timesEaten == 0
                              ? 'Not eaten yet'
                              : 'Eaten $_timesEaten '
                                    '${_timesEaten == 1 ? 'time' : 'times'}',
                          style: theme.textTheme.titleMedium,
                        ),
                      Wrap(
                        spacing: 4,
                        children: [
                          TextButton.icon(
                            onPressed: _pickImage,
                            icon: const Icon(Icons.image_outlined, size: 18),
                            label: Text(
                              _imagePath == null ? 'Photo' : 'Change',
                            ),
                          ),
                          TextButton(
                            onPressed: _pickCategory,
                            child: Text(
                              _category == null
                                  ? 'Category'
                                  : '${_category!.emoji} ${_category!.label}',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameController,
              autofocus: !editing,
              keyboardType: TextInputType.text,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Name is required'
                  : null,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: _filling ? AiClient.cancel : _fillWithAi,
                icon: _filling
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome, size: 18),
                label: Text(_filling ? 'Cancel' : 'Fill in with AI'),
              ),
            ),
            const SizedBox(height: 20),
            SegmentedButton<FoodBasis>(
              segments: const [
                ButtonSegment(value: FoodBasis.grams, label: Text('Solid (g)')),
                ButtonSegment(
                  value: FoodBasis.millilitres,
                  label: Text('Liquid (ml)'),
                ),
              ],
              selected: {_basis},
              showSelectedIcon: false,
              onSelectionChanged: (selection) {
                setState(() => _basis = selection.first);
                _onEdit();
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('Nutrition per', style: theme.textTheme.titleSmall),
                const SizedBox(width: 12),
                SizedBox(
                  width: 110,
                  child: TextFormField(
                    controller: _referenceController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      suffixText: _basis.label,
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Type what the package says, like 33 g = 100 kcal.',
              style: theme.textTheme.bodySmall,
            ),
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
              ),
              validator: (value) {
                final parsed = double.tryParse(
                  (value ?? '').trim().replaceAll(',', '.'),
                );
                if (parsed == null || parsed <= 0) {
                  return 'Calories are required';
                }
                if (isImplausibleEnergy(per100From(parsed, _reference))) {
                  return 'Above ${maxCaloriesPer100g.round()} kcal per 100 '
                      '${_basis.label} is impossible - pure fat is 900';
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
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _convertFromKilojoules,
                        child: Text(
                          'Convert to '
                          '${kilojoulesToKilocalories(_parse(_caloriesController)).round()} kcal',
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
            const SizedBox(height: 16),
            TextFormField(
              controller: _pieceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'One piece is (optional)',
                suffixText: _basis.label,
                helperText: 'Lets you log this food by count',
              ),
            ),
            if (_basis == FoodBasis.grams) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _cupController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'One cup weighs (optional)',
                  suffixText: 'g',
                  helperText:
                      'A cup is 250 ml. Fill one level and weigh it to log '
                      'by cup, tbsp or tsp.',
                  helperMaxLines: 2,
                ),
              ),
            ],
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Micronutrients'),
              subtitle: Text(
                'Per ${_reference.round()} ${_basis.label}. AI fills these, '
                'you can correct them.',
                style: theme.textTheme.bodySmall,
              ),
              children: [
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 3.2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 12,
                  children: [
                    for (final key in microKeys)
                      TextFormField(
                        controller: _micros[key],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: microLabels[key]!.$1,
                          suffixText: microLabels[key]!.$2,
                          isDense: true,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
            const Divider(height: 32),
            Text('Variations', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Raw, cooked, fried and so on, each with its own numbers. '
              'You pick one when logging.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _variantController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'The numbers above are for (optional)',
                hintText: 'Raw',
                isDense: true,
              ),
            ),
            for (final variant in _variants)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const EmojiBadge('🔁', size: 36),
                title: Text(variant.label),
                subtitle: Text(
                  '${variant.per100.calories.round()} kcal  ·  '
                  'P ${variant.per100.protein.round()}  '
                  'C ${variant.per100.carbs.round()}  '
                  'F ${variant.per100.fat.round()}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => _removeVariant(variant),
                ),
                onTap: () => _editVariant(variant),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _editVariant(),
                icon: const Icon(Icons.add),
                label: const Text('Add a variation'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VariantSheet extends StatefulWidget {
  const _VariantSheet({
    required this.variant,
    required this.unit,
    required this.foodName,
  });

  final _VariantDraft? variant;
  final String unit;
  final String foodName;

  @override
  State<_VariantSheet> createState() => _VariantSheetState();
}

class _VariantSheetState extends State<_VariantSheet> {
  late final _label = TextEditingController(text: widget.variant?.label ?? '');
  late final _values = [
    for (final value in [
      widget.variant?.per100.calories,
      widget.variant?.per100.protein,
      widget.variant?.per100.carbs,
      widget.variant?.per100.fat,
    ])
      TextEditingController(
        text: value == null ? '' : _CustomFoodPageState._initial(value),
      ),
  ];
  bool _filling = false;

  @override
  void dispose() {
    _label.dispose();
    for (final controller in _values) {
      controller.dispose();
    }
    super.dispose();
  }

  double _parse(int index) =>
      double.tryParse(_values[index].text.trim().replaceAll(',', '.')) ?? 0;

  Future<void> _fill() async {
    final label = _label.text.trim();
    if (label.isEmpty || widget.foodName.isEmpty) return;
    setState(() => _filling = true);
    try {
      final fill = await const FoodAi().fillFood(
        name: '${widget.foodName}, $label',
      );
      if (!mounted) return;
      setState(() {
        _values[0].text = fill.per100.calories.round().toString();
        _values[1].text = fill.per100.protein.toStringAsFixed(1);
        _values[2].text = fill.per100.carbs.toStringAsFixed(1);
        _values[3].text = fill.per100.fat.toStringAsFixed(1);
        _filling = false;
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() => _filling = false);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid =
        _label.text.trim().isNotEmpty &&
        _parse(0) > 0 &&
        !isImplausibleEnergy(_parse(0));
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.variant == null ? 'New variation' : 'Edit variation',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _label,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Variation',
              hintText: 'Cooked, boiled, fried',
            ),
          ),
          const SizedBox(height: 12),
          Text('Per 100 ${widget.unit}'),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (index, label) in const [
                (0, 'kcal'),
                (1, 'Protein'),
                (2, 'Carbs'),
                (3, 'Fat'),
              ]) ...[
                if (index > 0) const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _values[index],
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: label,
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton.icon(
                onPressed: _filling || _label.text.trim().isEmpty
                    ? null
                    : _fill,
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: Text(_filling ? 'Estimating…' : 'Fill in with AI'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: valid
                    ? () => Navigator.of(context).pop(
                        _VariantDraft(
                          id: widget.variant?.id,
                          label: _label.text.trim(),
                          per100: Per100(
                            calories: _parse(0),
                            protein: _parse(1),
                            carbs: _parse(2),
                            fat: _parse(3),
                          ),
                        ),
                      )
                    : null,
                child: const Text('Done'),
              ),
            ],
          ),
        ],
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
        isDense: true,
      ),
    );
  }
}
