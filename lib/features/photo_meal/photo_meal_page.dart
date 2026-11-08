import 'dart:io';

import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/photo_meal/data/deepseek_api.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class PhotoMealPage extends StatefulWidget {
  const PhotoMealPage({super.key, required this.date, this.meal});

  final DateTime date;
  final String? meal;

  @override
  State<PhotoMealPage> createState() => _PhotoMealPageState();
}

class _PhotoMealPageState extends State<PhotoMealPage> {
  static const _api = DeepSeekApi();
  static final _diary = DiaryRepository(AppDatabase.instance);
  static final _settings = SettingsStore.instance;

  final _picker = ImagePicker();

  File? _photo;
  List<MealItem>? _items;
  bool _loading = false;
  String? _error;

  Future<void> _pick(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1280,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    final key = await _settings.apiKey();
    if (!mounted) return;
    if (key == null || key.isEmpty) {
      setState(() => _error = 'Add your DeepSeek API key in Profile first.');
      return;
    }

    setState(() {
      _photo = File(picked.path);
      _loading = true;
      _error = null;
      _items = null;
    });

    try {
      final bytes = await picked.readAsBytes();
      final items = await _api.analyse(
        imageBytes: bytes,
        mimeType: picked.mimeType ?? 'image/jpeg',
        apiKey: key,
      );
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
        if (items.isEmpty) _error = 'No food recognised in that photo.';
      });
    } on DeepSeekException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not reach DeepSeek. Check your connection.';
      });
    }
  }

  DateTime _timestamp() {
    final now = DateTime.now();
    return dayStart(widget.date) == dayStart(now)
        ? now
        : widget.date.add(const Duration(hours: 12));
  }

  Future<void> _save() async {
    final items = _items;
    if (items == null || items.isEmpty) return;

    for (final item in items) {
      await _diary.add(
        FoodEntry.adHoc(
          name: item.name,
          grams: item.grams,
          loggedAt: _timestamp(),
          caloriesPer100g: item.caloriesPer100g,
          proteinPer100g: item.proteinPer100g,
          carbsPer100g: item.carbsPer100g,
          fatPer100g: item.fatPer100g,
          meal: widget.meal,
        ),
      );
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  void _removeItem(int index) {
    setState(() => _items!.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final total = items == null
        ? 0.0
        : items.fold<double>(0, (sum, item) => sum + item.calories);

    return Scaffold(
      appBar: AppBar(title: const Text('Estimate from photo')),
      bottomNavigationBar: items == null || items.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: _save,
                  child: Text('Log ${total.round()} kcal'),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_photo != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(_photo!, height: 200, fit: BoxFit.cover),
            ),
          if (_photo != null) const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Camera'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Gallery'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (items != null && items.isNotEmpty) ...[
            Text(
              'Check these before saving',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < items.length; i++)
              _ItemCard(
                item: items[i],
                onChanged: () => setState(() {}),
                onRemove: () => _removeItem(i),
              ),
          ],
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.onChanged,
    required this.onRemove,
  });

  final MealItem item;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextFormField(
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
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    label: 'Grams',
                    value: item.grams,
                    onChanged: (value) {
                      item.grams = value;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _NumberField(
                    label: 'kcal / 100 g',
                    value: item.caloriesPer100g,
                    onChanged: (value) {
                      item.caloriesPer100g = value;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${item.calories.round()} kcal  -  '
              'P ${(item.proteinPer100g * item.grams / 100).round()} g  '
              'C ${(item.carbsPer100g * item.grams / 100).round()} g  '
              'F ${(item.fatPer100g * item.grams / 100).round()} g',
              style: Theme.of(context).textTheme.bodySmall,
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
      initialValue: value.round().toString(),
      decoration: InputDecoration(labelText: label, isDense: true),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (text) {
        final parsed = double.tryParse(text.replaceAll(',', '.'));
        if (parsed != null && parsed >= 0) onChanged(parsed);
      },
    );
  }
}
