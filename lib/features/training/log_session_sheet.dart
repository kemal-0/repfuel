import 'dart:math' as math;

import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/material.dart';

class LoggedSession {
  const LoggedSession(this.sets, this.day);
  final List<SetLog> sets;
  final DateTime day;
}

Future<LoggedSession?> showLogSessionSheet({
  required BuildContext context,
  required Exercise exercise,
  required SessionLog? last,
  required bool perSet,
}) => showModalBottomSheet<LoggedSession>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) =>
      _LogSessionSheet(exercise: exercise, last: last, perSet: perSet),
);

class _Row {
  _Row(double? kg, double? amount)
    : kg = TextEditingController(text: kg == null ? '' : trimNumber(kg)),
      amount = TextEditingController(
        text: amount == null ? '' : trimNumber(amount),
      );

  final TextEditingController kg;
  final TextEditingController amount;
}

class _LogSessionSheet extends StatefulWidget {
  const _LogSessionSheet({
    required this.exercise,
    required this.last,
    required this.perSet,
  });

  final Exercise exercise;
  final SessionLog? last;
  final bool perSet;

  @override
  State<_LogSessionSheet> createState() => _LogSessionSheetState();
}

class _LogSessionSheetState extends State<_LogSessionSheet> {
  late final List<_Row> _rows;
  DateTime _day = dayStart(DateTime.now());
  String? _error;

  ExerciseKind get _kind => widget.exercise.kind;
  bool get _showAmount => widget.perSet || !_kind.usesWeight;

  @override
  void initState() {
    super.initState();
    final previous = widget.last?.sets ?? const <SetLog>[];
    final count = widget.perSet
        ? math.max(math.max(widget.exercise.sets, previous.length), 1)
        : 1;
    _rows = [
      for (var i = 0; i < count; i++)
        previous.isEmpty
            ? _Row(null, null)
            : _Row(
                _fromKg(previous[math.min(i, previous.length - 1)].kg),
                previous[math.min(i, previous.length - 1)].amount,
              ),
    ];
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.kg.dispose();
      row.amount.dispose();
    }
    super.dispose();
  }

  static double? _fromKg(double? kg) => kg == null ? null : Units.fromKg(kg);

  static double? _parse(String text) {
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    return value == null || value <= 0 ? null : value;
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _day = dayStart(picked));
  }

  void _save() {
    final sets = <SetLog>[];
    for (final row in _rows) {
      final kg = _kind.usesWeight ? _parse(row.kg.text) : null;
      if (kg != null && Units.toKg(kg) > 1000) {
        setState(() => _error = 'That weight looks too high.');
        return;
      }
      final amount = _showAmount ? _parse(row.amount.text) : null;
      if (_kind.usesWeight ? kg == null : amount == null) continue;
      sets.add(SetLog(kg: kg == null ? null : Units.toKg(kg), amount: amount));
    }
    if (sets.isEmpty) {
      setState(() => _error = 'Enter at least one set.');
      return;
    }
    Navigator.of(context).pop(LoggedSession(sets, _day));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = widget.last;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.exercise.name, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              last == null
                  ? 'Target ${widget.exercise.scheme}'
                  : 'Target ${widget.exercise.scheme}  ·  '
                        'Last ${last.summary(_kind)}',
              style: theme.textTheme.bodySmall,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _pickDay,
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Text(
                  _day == dayStart(DateTime.now()) ? 'Today' : dayKey(_day),
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    if (widget.perSet)
                      SizedBox(width: 28, child: Text('${i + 1}')),
                    if (_kind.usesWeight)
                      Expanded(
                        child: TextField(
                          controller: _rows[i].kg,
                          autofocus: i == 0,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Weight',
                            suffixText: Units.weight.label,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    if (_kind.usesWeight && _showAmount)
                      const SizedBox(width: 12),
                    if (_showAmount)
                      Expanded(
                        child: TextField(
                          controller: _rows[i].amount,
                          autofocus: i == 0 && !_kind.usesWeight,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: _kind.amountLabel,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    if (widget.perSet)
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: 'Remove set',
                        onPressed: _rows.length == 1
                            ? null
                            : () => setState(() => _rows.removeAt(i)),
                      ),
                  ],
                ),
              ),
            if (widget.perSet)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(
                    () => _rows.add(
                      _Row(
                        _parse(_rows.last.kg.text),
                        _parse(_rows.last.amount.text),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('Add set'),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 8),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
