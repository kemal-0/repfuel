import 'package:custom_tracker/app/brand.dart';
import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:flutter/material.dart';

class AmountResult {
  const AmountResult({
    required this.base,
    required this.amount,
    required this.unit,
    this.newPieceSize,
    this.food,
    this.time,
  });

  final double base;
  final double amount;
  final AmountUnit unit;
  final double? newPieceSize;
  final Food? food;
  final TimeOfDay? time;
}

Future<AmountResult?> showAmountSheet({
  required BuildContext context,
  required String title,
  required FoodBasis basis,
  required Per100 per100,
  double? pieceSize,
  double? cupGrams,
  double? initialAmount,
  AmountUnit? initialUnit,
  double? initialBase,
  List<Food> variants = const [],
  Food? selected,
  bool savesPieceSize = false,
  TimeOfDay? time,
  String action = 'Save',
}) => showModalBottomSheet<AmountResult>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _AmountSheet(
    title: title,
    basis: basis,
    per100: per100,
    pieceSize: pieceSize,
    cupGrams: cupGrams,
    initialAmount: initialAmount,
    initialUnit: initialUnit,
    initialBase: initialBase,
    variants: variants,
    selected: selected,
    savesPieceSize: savesPieceSize,
    time: time,
    action: action,
  ),
);

class _AmountSheet extends StatefulWidget {
  const _AmountSheet({
    required this.title,
    required this.basis,
    required this.per100,
    required this.pieceSize,
    required this.cupGrams,
    required this.initialAmount,
    required this.initialUnit,
    required this.initialBase,
    required this.variants,
    required this.selected,
    required this.savesPieceSize,
    required this.time,
    required this.action,
  });

  final String title;
  final FoodBasis basis;
  final Per100 per100;
  final double? pieceSize;
  final double? cupGrams;
  final double? initialAmount;
  final AmountUnit? initialUnit;
  final double? initialBase;
  final List<Food> variants;
  final Food? selected;
  final bool savesPieceSize;
  final TimeOfDay? time;
  final String action;

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  late Food? _food = widget.selected;
  late TimeOfDay? _time = widget.time;

  double? get _knownPiece => _food?.pieceSize ?? widget.pieceSize;
  double? get _cupGrams => widget.basis == FoodBasis.grams
      ? (_food?.cupGrams ?? widget.cupGrams)
      : null;
  Per100 get _per100 => _food?.per100 ?? widget.per100;

  List<AmountUnit> get _units =>
      AmountUnit.forBasis(widget.basis, cupGrams: _cupGrams);

  late AmountUnit _unit = _initialUnit();

  AmountUnit _initialUnit() {
    final initial = widget.initialUnit;
    if (initial != null && _units.contains(initial)) return initial;
    return _knownPiece != null ? AmountUnit.pieces : _units.first;
  }

  late final _amount = TextEditingController(text: _format(_initialAmount()));

  double _initialAmount() {
    final initial = widget.initialAmount;
    if (initial == null) return _defaultAmount(_unit);
    if (widget.initialUnit == null || widget.initialUnit == _unit) {
      return initial;
    }
    final base = widget.initialBase;
    if (base == null) return _defaultAmount(_unit);
    final converted = _unit.fromBase(
      base,
      pieceSize: _knownPiece,
      cupGrams: _cupGrams,
    );
    return converted > 0 ? _rounded(_unit, converted) : _defaultAmount(_unit);
  }

  static double _rounded(AmountUnit unit, double value) {
    if (unit == AmountUnit.grams || unit == AmountUnit.millilitres) {
      return value.roundToDouble();
    }
    final quarter = (value * 4).round() / 4;
    return quarter > 0 ? quarter : value;
  }

  final _pieceSize = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _pieceSize.dispose();
    super.dispose();
  }

  static double _defaultAmount(AmountUnit unit) => switch (unit) {
    AmountUnit.grams || AmountUnit.millilitres => 100,
    AmountUnit.ounces || AmountUnit.fluidOunces => 4,
    _ => 1,
  };

  static String _format(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    final fixed = value.toStringAsFixed(value < 10 ? 2 : 1);
    return fixed
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  static double? _parse(String text) {
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    return value == null || value <= 0 ? null : value;
  }

  bool get _needsPieceSize => _unit == AmountUnit.pieces && _knownPiece == null;

  double? get _effectivePieceSize => _knownPiece ?? _parse(_pieceSize.text);

  double? _baseFor(AmountUnit unit, double? amount) {
    if (amount == null) return null;
    if (unit == AmountUnit.pieces && _effectivePieceSize == null) return null;
    return unit.toBase(
      amount,
      pieceSize: _effectivePieceSize,
      cupGrams: _cupGrams,
    );
  }

  double? get _base => _baseFor(_unit, _parse(_amount.text));

  void _switchUnit(AmountUnit unit) {
    final base = _base;
    setState(() {
      _unit = unit;
      final converted = base == null
          ? null
          : unit.fromBase(
              base,
              pieceSize: _effectivePieceSize,
              cupGrams: _cupGrams,
            );
      _amount.text = _format(
        converted == null || converted <= 0
            ? _defaultAmount(unit)
            : _rounded(unit, converted),
      );
    });
  }

  void _selectVariant(Food variant) {
    final base = _base;
    setState(() {
      _food = variant;
      if (_units.contains(_unit)) return;
      _unit = _units.first;
      _amount.text = _format(
        base == null ? _defaultAmount(_unit) : _rounded(_unit, base),
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? TimeOfDay.now(),
    );
    if (picked != null) setState(() => _time = picked);
  }

  void _submit() {
    final base = _base;
    final amount = _parse(_amount.text);
    if (base == null || amount == null) return;
    Navigator.of(context).pop(
      AmountResult(
        base: base,
        amount: amount,
        unit: _unit,
        newPieceSize: _needsPieceSize ? _effectivePieceSize : null,
        food: _food,
        time: _time,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = Brand.of(context);
    final base = _base;
    final per100 = _per100;
    double part(double per) => per * (base ?? 0) / 100;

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
          Row(
            children: [
              Expanded(
                child: Text(widget.title, style: theme.textTheme.titleLarge),
              ),
              if (widget.time != null)
                ActionChip(
                  avatar: const Icon(Icons.schedule, size: 16),
                  label: Text(_time!.format(context)),
                  onPressed: _pickTime,
                ),
            ],
          ),
          if (widget.variants.length > 1) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final variant in widget.variants)
                  ChoiceChip(
                    label: Text(variant.variant ?? 'Default'),
                    selected: _food?.id == variant.id,
                    showCheckmark: false,
                    onSelected: (_) => _selectVariant(variant),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: true,
            style: theme.textTheme.headlineMedium,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Amount',
              suffixText: _unit.label,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final unit in _units)
                ChoiceChip(
                  label: Text(unit.label),
                  selected: _unit == unit,
                  showCheckmark: false,
                  onSelected: (_) => _switchUnit(unit),
                ),
            ],
          ),
          if (_unit.isSpoonOrCup)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                widget.basis == FoodBasis.grams
                    ? '1 cup (250 ml) of this weighs '
                          '${_cupGrams!.round()} g'
                    : '1 cup is 250 ml, 1 tbsp 15 ml, 1 tsp 5 ml',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (_needsPieceSize) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _pieceSize,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'One piece is',
                suffixText: widget.basis.label,
                helperText: widget.savesPieceSize
                    ? 'Saved with this food for next time'
                    : 'Used for this entry only',
              ),
            ),
          ],
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Row(
              key: ValueKey(base == null),
              children: base == null
                  ? [Text('Enter an amount', style: theme.textTheme.bodyMedium)]
                  : [
                      Text(
                        '${part(per100.calories).round()} kcal',
                        style: theme.textTheme.titleLarge,
                      ),
                      const Spacer(),
                      _Macro('P', part(per100.protein), brand.protein),
                      _Macro('C', part(per100.carbs), brand.carbs),
                      _Macro('F', part(per100.fat), brand.fat),
                    ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: base == null ? null : _submit,
            child: Text(widget.action),
          ),
        ],
      ),
    );
  }
}

class _Macro extends StatelessWidget {
  const _Macro(this.label, this.grams, this.color);

  final String label;
  final double grams;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 12),
    child: Text(
      '$label ${grams.round()} g',
      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
    ),
  );
}
