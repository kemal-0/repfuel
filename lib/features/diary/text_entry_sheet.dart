import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:flutter/material.dart';

class TextEntry {
  const TextEntry({required this.name, required this.values});
  final String name;
  final Per100 values;
}

Future<TextEntry?> showTextEntrySheet({
  required BuildContext context,
  TextEntry? existing,
}) => showModalBottomSheet<TextEntry>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _TextEntrySheet(existing: existing),
);

class _TextEntrySheet extends StatefulWidget {
  const _TextEntrySheet({required this.existing});

  final TextEntry? existing;

  @override
  State<_TextEntrySheet> createState() => _TextEntrySheetState();
}

class _TextEntrySheetState extends State<_TextEntrySheet> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _calories = _field(widget.existing?.values.calories);
  late final _protein = _field(widget.existing?.values.protein);
  late final _carbs = _field(widget.existing?.values.carbs);
  late final _fat = _field(widget.existing?.values.fat);
  String? _error;
  bool _filling = false;

  Future<void> _fill() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Describe what you ate first.');
      return;
    }
    setState(() {
      _filling = true;
      _error = null;
    });
    try {
      final result = await const FoodAi().estimateMeal(
        text: name,
        foods: const [],
        fast: true,
      );
      if (!mounted) return;
      if (result.items.isEmpty) {
        setState(() {
          _filling = false;
          _error = 'Could not estimate that. Add a few more words.';
        });
        return;
      }
      double sum(double Function(MealDraftItem item) part) =>
          result.items.fold(0, (total, item) => total + part(item));
      double portion(double per, MealDraftItem item) => per * item.base / 100;
      setState(() {
        _filling = false;
        _calories.text = sum((i) => i.calories).round().toString();
        _protein.text = sum((i) => portion(i.per100.protein, i))
            .round()
            .toString();
        _carbs.text = sum((i) => portion(i.per100.carbs, i)).round().toString();
        _fat.text = sum((i) => portion(i.per100.fat, i)).round().toString();
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _filling = false;
        _error = e is AiCancelled ? null : e.message;
      });
    }
  }

  static TextEditingController _field(double? value) => TextEditingController(
    text: value == null || value == 0 ? '' : value.round().toString(),
  );

  static double _parse(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.')) ?? 0;

  @override
  void dispose() {
    _name.dispose();
    _calories.dispose();
    _protein.dispose();
    _carbs.dispose();
    _fat.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final calories = _parse(_calories);
    if (name.isEmpty || calories <= 0) {
      setState(() => _error = 'Enter a description and calories.');
      return;
    }
    Navigator.of(context).pop(
      TextEntry(
        name: name,
        values: Per100(
          calories: calories,
          protein: _parse(_protein),
          carbs: _parse(_carbs),
          fat: _parse(_fat),
        ),
      ),
    );
  }

  Widget _macro(TextEditingController controller, String label) => Expanded(
    child: TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        suffixText: 'g',
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          Text('Quick entry', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'For one-off meals. Not added to your food database.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            autofocus: widget.existing == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'What did you eat?',
              hintText: 'Medium latte with oat milk',
              border: OutlineInputBorder(),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _filling ? AiClient.cancel : _fill,
              icon: _filling
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome, size: 18),
              label: Text(_filling ? 'Cancel' : 'Fill in with AI'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _calories,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Calories',
              suffixText: 'kcal',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _macro(_protein, 'Protein'),
              const SizedBox(width: 8),
              _macro(_carbs, 'Carbs'),
              const SizedBox(width: 8),
              _macro(_fat, 'Fat'),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
    );
  }
}
