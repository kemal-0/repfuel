import 'package:custom_tracker/features/training/data/training_types.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

enum WeightScale {
  body([0, 10, 20, 30, 40, 50, 60, 70, 80, 90], 500, 70),
  lifting([0, 25, 50, 75], 1000, 20);

  const WeightScale(this.fractions, this.maxKg, this.startKg);

  final List<int> fractions;
  final double maxKg;
  final double startKg;

  String fractionLabel(int hundredths) => this == WeightScale.body
      ? '${hundredths ~/ 10}'
      : hundredths.toString().padLeft(2, '0');
}

double? _parse(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

double roundWeight(double value) => (value * 10).round() / 10;

Future<double?> showWeightPicker(
  BuildContext context, {
  required String title,
  required double? initial,
  WeightScale scale = WeightScale.body,
  WeightUnit? unit,
}) {
  final shown = unit ?? Units.weight;
  return showModalBottomSheet<double>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _WeightSheet(
      title: title,
      initial: initial ?? (scale.startKg / shown.kilograms).roundToDouble(),
      scale: scale,
      unit: shown,
    ),
  );
}

class _WeightSheet extends StatefulWidget {
  const _WeightSheet({
    required this.title,
    required this.initial,
    required this.scale,
    required this.unit,
  });

  final String title;
  final double initial;
  final WeightScale scale;
  final WeightUnit unit;

  @override
  State<_WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends State<_WeightSheet> {
  late final _max = (widget.scale.maxKg / widget.unit.kilograms).floor();
  late final _text = TextEditingController(text: trimNumber(widget.initial));
  late final FixedExtentScrollController _whole;
  late final FixedExtentScrollController _fraction;
  late int _wholeValue;
  late int _fractionIndex;
  bool _syncing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _split(widget.initial);
    _whole = FixedExtentScrollController(initialItem: _wholeValue);
    _fraction = FixedExtentScrollController(initialItem: _fractionIndex);
  }

  @override
  void dispose() {
    _text.dispose();
    _whole.dispose();
    _fraction.dispose();
    super.dispose();
  }

  void _split(double value) {
    final hundredths = (value * 100).round().clamp(0, _max * 100);
    _wholeValue = hundredths ~/ 100;
    final rest = hundredths % 100;
    final options = widget.scale.fractions;
    _fractionIndex = 0;
    for (var i = 1; i < options.length; i++) {
      if ((options[i] - rest).abs() < (options[_fractionIndex] - rest).abs()) {
        _fractionIndex = i;
      }
    }
  }

  void _onWheel() {
    if (_syncing) return;
    final value = _wholeValue + widget.scale.fractions[_fractionIndex] / 100;
    setState(() {
      _text.text = trimNumber(value);
      _error = null;
    });
  }

  void _onTyped(String text) {
    if (_error != null) setState(() => _error = null);
    final value = _parse(text);
    if (value == null || value < 0) return;
    _split(value);
    _syncing = true;
    _whole.jumpToItem(_wholeValue);
    _fraction.jumpToItem(_fractionIndex);
    _syncing = false;
  }

  void _done() {
    final value = _parse(_text.text);
    final valid =
        value != null &&
        value <= _max &&
        (value > 0 || (value == 0 && widget.scale == WeightScale.lifting));
    if (!valid) {
      setState(() => _error = 'Enter a valid weight');
      return;
    }
    Navigator.of(context).pop(value);
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int count,
    required String Function(int) label,
    required ValueChanged<int> onChanged,
  }) {
    final style = Theme.of(context).textTheme.headlineSmall;
    return Expanded(
      child: CupertinoPicker.builder(
        scrollController: controller,
        itemExtent: 44,
        useMagnifier: true,
        magnification: 1.1,
        onSelectedItemChanged: onChanged,
        childCount: count,
        itemBuilder: (_, index) =>
            Center(child: Text(label(index), style: style)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('weight-input'),
            controller: _text,
            onChanged: _onTyped,
            onTap: () => _text.selection = TextSelection(
              baseOffset: 0,
              extentOffset: _text.text.length,
            ),
            onSubmitted: (_) => _done(),
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: theme.textTheme.headlineMedium,
            decoration: InputDecoration(
              suffixText: widget.unit.label,
              helperText: 'Scroll, or tap the number to type',
              errorText: _error,
            ),
          ),
          SizedBox(
            height: 200,
            child: Row(
              children: [
                _wheel(
                  controller: _whole,
                  count: _max + 1,
                  label: (index) => '$index',
                  onChanged: (index) {
                    if (_syncing) return;
                    _wholeValue = index;
                    _onWheel();
                  },
                ),
                Text('.', style: theme.textTheme.headlineSmall),
                _wheel(
                  controller: _fraction,
                  count: widget.scale.fractions.length,
                  label: (index) =>
                      widget.scale.fractionLabel(widget.scale.fractions[index]),
                  onChanged: (index) {
                    if (_syncing) return;
                    _fractionIndex = index;
                    _onWheel();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _done, child: const Text('Done')),
        ],
      ),
    );
  }
}

class WeightField extends StatelessWidget {
  const WeightField({
    super.key,
    required this.controller,
    this.label = 'Weight',
    this.scale = WeightScale.body,
    this.unit,
    this.onChanged,
    this.errorText,
    this.border,
    this.textAlign = TextAlign.start,
    this.dense = false,
    this.clearable = false,
  });

  final TextEditingController controller;
  final String label;
  final WeightScale scale;
  final WeightUnit? unit;
  final VoidCallback? onChanged;
  final String? errorText;
  final InputBorder? border;
  final TextAlign textAlign;
  final bool dense;
  final bool clearable;

  Future<void> _pick(BuildContext context) async {
    final value = await showWeightPicker(
      context,
      title: label,
      initial: _parse(controller.text),
      scale: scale,
      unit: unit,
    );
    if (value == null || !context.mounted) return;
    controller.text = trimNumber(value);
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => TextField(
      controller: controller,
      readOnly: true,
      showCursor: false,
      enableInteractiveSelection: false,
      textAlign: textAlign,
      onTap: () => _pick(context),
      decoration: InputDecoration(
        labelText: label,
        suffixText: (unit ?? Units.weight).label,
        errorText: errorText,
        border: border,
        isDense: dense,
        suffixIcon: clearable && controller.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear),
                tooltip: 'Clear',
                onPressed: () {
                  controller.clear();
                  onChanged?.call();
                },
              )
            : null,
      ),
    ),
  );
}
