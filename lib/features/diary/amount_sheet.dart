import 'package:custom_tracker/shared/amount_unit.dart';
import 'package:flutter/material.dart';

class AmountResult {
  const AmountResult({
    required this.base,
    required this.amount,
    required this.unit,
    this.newPieceSize,
  });

  final double base;
  final double amount;
  final AmountUnit unit;
  final double? newPieceSize;
}

Future<AmountResult?> showAmountSheet({
  required BuildContext context,
  required String title,
  required FoodBasis basis,
  required Per100 per100,
  double? pieceSize,
  double? initialAmount,
  AmountUnit? initialUnit,
}) => showModalBottomSheet<AmountResult>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _AmountSheet(
    title: title,
    basis: basis,
    per100: per100,
    pieceSize: pieceSize,
    initialAmount: initialAmount,
    initialUnit: initialUnit,
  ),
);

class _AmountSheet extends StatefulWidget {
  const _AmountSheet({
    required this.title,
    required this.basis,
    required this.per100,
    required this.pieceSize,
    required this.initialAmount,
    required this.initialUnit,
  });

  final String title;
  final FoodBasis basis;
  final Per100 per100;
  final double? pieceSize;
  final double? initialAmount;
  final AmountUnit? initialUnit;

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  late AmountUnit _unit =
      widget.initialUnit ??
      (widget.pieceSize != null
          ? AmountUnit.pieces
          : AmountUnit.forBasis(widget.basis).first);

  late final _amount = TextEditingController(
    text: _format(
      widget.initialAmount ?? (_unit == AmountUnit.pieces ? 1 : 100),
    ),
  );
  final _pieceSize = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _pieceSize.dispose();
    super.dispose();
  }

  static String _format(double value) => value == value.roundToDouble()
      ? value.round().toString()
      : value.toStringAsFixed(1);

  static double? _parse(String text) {
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    return value == null || value <= 0 ? null : value;
  }

  bool get _needsPieceSize =>
      _unit == AmountUnit.pieces && widget.pieceSize == null;

  double? get _effectivePieceSize =>
      widget.pieceSize ?? _parse(_pieceSize.text);

  double? get _base {
    final amount = _parse(_amount.text);
    if (amount == null) return null;
    if (_unit == AmountUnit.pieces && _effectivePieceSize == null) return null;
    return _unit.toBase(amount, pieceSize: _effectivePieceSize);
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = _base;
    double part(double per) => per * (base ?? 0) / 100;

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
          Text(widget.title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Amount',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final unit in AmountUnit.forBasis(widget.basis))
                ChoiceChip(
                  label: Text(unit.label),
                  selected: _unit == unit,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _unit = unit),
                ),
            ],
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
                helperText: 'Saved with this food for next time',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            base == null
                ? 'Enter an amount'
                : '${part(widget.per100.calories).round()} kcal  ·  '
                      'P ${part(widget.per100.protein).round()} g  ·  '
                      'C ${part(widget.per100.carbs).round()} g  ·  '
                      'F ${part(widget.per100.fat).round()} g',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: base == null ? null : _submit,
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
