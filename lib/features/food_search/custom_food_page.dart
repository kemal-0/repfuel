import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/nutrition_limits.dart';
import 'package:custom_tracker/shared/widgets/food_thumb.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class CustomFoodPage extends StatefulWidget {
  const CustomFoodPage({super.key, this.initialName, this.food});

  final String? initialName;
  final Food? food;

  @override
  State<CustomFoodPage> createState() => _CustomFoodPageState();
}

class _CustomFoodPageState extends State<CustomFoodPage> {
  static final _repository = FoodSearchRepository(AppDatabase.instance);

  final _formKey = GlobalKey<FormState>();

  late final _nameController = TextEditingController(
    text: widget.food?.name ?? widget.initialName ?? '',
  );
  late final _brandController = TextEditingController(
    text: widget.food?.brand ?? '',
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

  late FoodBasis _basis = widget.food?.basis ?? FoodBasis.grams;
  late String? _imagePath = widget.food?.imagePath;
  late final String _baseline;
  bool _dirty = false;

  static String _initial(double? value) {
    if (value == null || value == 0) return '';
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toString();
  }

  String get _signature => [
    _nameController.text,
    _brandController.text,
    _referenceController.text,
    _caloriesController.text,
    _proteinController.text,
    _carbsController.text,
    _fatController.text,
    _pieceController.text,
    _basis.name,
    _imagePath ?? '',
  ].join('\n');

  void _onEdit() {
    final dirty = _signature != _baseline;
    if (dirty != _dirty) setState(() => _dirty = dirty);
  }

  @override
  void initState() {
    super.initState();
    _baseline = _signature;
    for (final controller in [
      _nameController,
      _brandController,
      _referenceController,
      _caloriesController,
      _proteinController,
      _carbsController,
      _fatController,
      _pieceController,
    ]) {
      controller.addListener(_onEdit);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _referenceController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    _pieceController.dispose();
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
      _caloriesController.text = kilojoulesToKilocalories(
        value,
      ).round().toString();
    });
    _formKey.currentState?.validate();
  }

  Future<void> _pickImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Camera'),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Gallery'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 600,
      imageQuality: 80,
    );
    if (picked == null) return;
    final name = await FoodImages.save(await picked.readAsBytes());
    if (!mounted) return;
    setState(() => _imagePath = name);
    _onEdit();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final brand = _brandController.text.trim();
    final existing = widget.food;
    final piece = _parse(_pieceController);
    final food = Food(
      id: existing?.id,
      name: _nameController.text.trim(),
      brand: brand.isEmpty ? null : brand,
      barcode: existing?.barcode,
      imageUrl: existing?.imageUrl,
      imagePath: _imagePath,
      caloriesPer100g: _per100(_caloriesController),
      proteinPer100g: _per100(_proteinController),
      carbsPer100g: _per100(_carbsController),
      fatPer100g: _per100(_fatController),
      source: existing?.source ?? FoodSource.user,
      basis: _basis,
      pieceSize: piece > 0 ? piece : null,
      micros: existing?.micros,
    );
    final saved = await _repository.saveCustom(food);
    if (existing != null && _macrosChanged(existing, food)) {
      await _offerCorrection(food);
    }
    if (!mounted) return;
    Navigator.of(context).pop(saved);
  }

  static bool _macrosChanged(Food a, Food b) =>
      a.caloriesPer100g != b.caloriesPer100g ||
      a.proteinPer100g != b.proteinPer100g ||
      a.carbsPer100g != b.carbsPer100g ||
      a.fatPer100g != b.fatPer100g;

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

    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit food' : 'Custom food')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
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
                FoodThumb(
                  food: Food(
                    name: '',
                    caloriesPer100g: 0,
                    imagePath: _imagePath,
                    imageUrl: widget.food?.imageUrl,
                  ),
                ),
                const SizedBox(width: 12),
                TextButton(
                  onPressed: _pickImage,
                  child: Text(_imagePath == null ? 'Add photo' : 'Change photo'),
                ),
              ],
            ),
            const SizedBox(height: 12),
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
              onSelectionChanged: (selection) =>
                  setState(() => _basis = selection.first),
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
                      border: const OutlineInputBorder(),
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
                border: OutlineInputBorder(),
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
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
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
                border: const OutlineInputBorder(),
              ),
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
