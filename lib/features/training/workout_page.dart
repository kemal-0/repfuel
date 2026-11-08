import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/rest_timer.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/notifications.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/material.dart';

enum _Leave { save, discard }

class _SetRow {
  _SetRow(double? kg, double? amount)
    : kg = TextEditingController(text: kg == null ? '' : trimNumber(kg)),
      amount = TextEditingController(
        text: amount == null ? '' : trimNumber(amount),
      );

  final TextEditingController kg;
  final TextEditingController amount;
  bool done = false;

  void dispose() {
    kg.dispose();
    amount.dispose();
  }
}

class _Entry {
  _Entry(this.exercise, this.last, this.rows);

  final Exercise exercise;
  final SessionLog? last;
  final List<_SetRow> rows;

  bool get started => rows.any((row) => row.done);
}

double? _parse(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value == null || value <= 0 ? null : value;
}

List<SetLog> doneSets(
  ExerciseKind kind,
  Iterable<(String, String, bool)> rows,
) {
  final sets = <SetLog>[];
  for (final (kgText, amountText, done) in rows) {
    if (!done) continue;
    final kg = kind.usesWeight ? _parse(kgText) : null;
    final amount = _parse(amountText);
    if (kind.usesWeight ? kg == null : amount == null) continue;
    sets.add(SetLog(kg: kg == null ? null : Units.toKg(kg), amount: amount));
  }
  return sets;
}

class WorkoutPage extends StatefulWidget {
  const WorkoutPage({super.key, required this.day});

  final ProgramDay day;

  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  static final _repository = TrainingRepository(AppDatabase.instance);

  late final RestTimer _timer;
  List<_Entry> _entries = const [];
  bool _loading = true;
  bool _saving = false;
  bool _fullScreen = false;

  bool get _started => _entries.any((entry) => entry.started);

  @override
  void initState() {
    super.initState();
    _timer = RestTimer(
      onSchedule: (end) =>
          RestNotifications.instance.schedule(end, fullScreen: _fullScreen),
      onCancel: RestNotifications.instance.cancel,
    );
    _load();
  }

  @override
  void dispose() {
    _timer.skip();
    _timer.dispose();
    for (final entry in _entries) {
      for (final row in entry.rows) {
        row.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _load() async {
    final settings = SettingsStore.instance;
    await settings.loadUnits();
    _fullScreen = await settings.fullScreenRestAlert();

    final entries = <_Entry>[];
    for (final exercise in widget.day.exercises) {
      final sessions = await _repository.sessions(exercise.defId);
      final last = sessions.isEmpty ? null : sessions.last;
      final previous = last?.sets ?? const <SetLog>[];
      final count = exercise.sets < 1 ? 1 : exercise.sets;
      entries.add(
        _Entry(exercise, last, [
          for (var i = 0; i < count; i++) _prefill(previous, i),
        ]),
      );
    }
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  _SetRow _prefill(List<SetLog> previous, int index) {
    if (previous.isEmpty) return _SetRow(null, null);
    final set = previous[index < previous.length ? index : previous.length - 1];
    return _SetRow(set.kg == null ? null : Units.fromKg(set.kg!), set.amount);
  }

  void _toggle(_Entry entry, _SetRow row) {
    setState(() => row.done = !row.done);
    if (row.done) _timer.start(restSeconds(entry.exercise.rest));
  }

  Future<bool> _save() async {
    if (_saving) return false;
    for (final entry in _entries) {
      if (!entry.exercise.kind.usesWeight) continue;
      for (final row in entry.rows.where((row) => row.done)) {
        final kg = _parse(row.kg.text);
        if (kg != null && Units.toKg(kg) > 1000) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${entry.exercise.name}: weight looks too high.'),
            ),
          );
          return false;
        }
      }
    }
    setState(() => _saving = true);
    for (final entry in _entries) {
      final sets = doneSets(entry.exercise.kind, [
        for (final row in entry.rows) (row.kg.text, row.amount.text, row.done),
      ]);
      if (sets.isEmpty) continue;
      await _repository.logSession(entry.exercise.defId, sets);
    }
    return true;
  }

  Future<void> _finish() async {
    if (!_started) {
      Navigator.of(context).pop();
      return;
    }
    if (!await _save() || !mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _confirmLeave() async {
    final choice = await showDialog<_Leave>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave workout?'),
        content: const Text('You have completed sets that are not saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Keep training'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(_Leave.discard),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_Leave.save),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == _Leave.save) {
      if (!await _save() || !mounted) return;
      Navigator.of(context).pop(true);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_started || _saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.day.name.trim().isEmpty ? 'Workout' : widget.day.name,
          ),
          actions: [
            TextButton(
              onPressed: _loading ? null : _finish,
              child: const Text('Finish'),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  for (final entry in _entries) _buildExercise(entry),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _finish,
                    child: const Text('Finish workout'),
                  ),
                ],
              ),
        bottomNavigationBar: RestTimerBar(timer: _timer),
      ),
    );
  }

  Widget _buildExercise(_Entry entry) {
    final theme = Theme.of(context);
    final exercise = entry.exercise;
    final kind = exercise.kind;
    final last = entry.last;
    final addWeight = shouldAddWeight(kind, exercise.target, last);

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(exercise.name, style: theme.textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(
            [
              'Target ${exercise.scheme}',
              if (exercise.rest != null) 'Rest ${exercise.rest!.clockLabel}',
            ].join('  ·  '),
            style: theme.textTheme.bodySmall,
          ),
          if (last != null)
            Text(
              'Last ${last.summary(kind)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          if (addWeight)
            Text(
              'Every set hit the top of the range. Try adding weight.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          const SizedBox(height: 8),
          for (var i = 0; i < entry.rows.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(width: 28, child: Text('${i + 1}')),
                  if (kind.usesWeight) ...[
                    Expanded(
                      child: _field(
                        entry.rows[i].kg,
                        'Weight',
                        suffix: Units.weight.label,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: _field(entry.rows[i].amount, kind.amountLabel),
                  ),
                  IconButton(
                    tooltip: entry.rows[i].done ? 'Undo set' : 'Done',
                    icon: Icon(
                      entry.rows[i].done
                          ? Icons.check_circle
                          : Icons.check_circle_outline,
                      color: entry.rows[i].done
                          ? theme.colorScheme.primary
                          : null,
                    ),
                    onPressed: () => _toggle(entry, entry.rows[i]),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? suffix,
  }) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    );
  }
}
