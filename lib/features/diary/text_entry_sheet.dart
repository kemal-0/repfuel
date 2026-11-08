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
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Quick entry', style: theme.textTheme.titleMedium),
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
              border: OutlineInputBorder(),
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
