import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/rest_timer.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/notifications.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/material.dart';

enum _Phase { lifting, resting, finished }

enum _Leave { save, discard }

class _Entry {
  _Entry(this.exercise, this.last);

  final Exercise exercise;
  final SessionLog? last;
  final done = <SetLog>[];
  bool saved = false;

  int get count => exercise.sets < 1 ? 1 : exercise.sets;
}

double? _parse(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value == null || value <= 0 ? null : value;
}

SetLog? parseSet(ExerciseKind kind, String weight, String amount) {
  final reps = _parse(amount);
  if (reps == null) return null;
  if (!kind.usesWeight) return SetLog(kg: null, amount: reps);
  final shown = _parse(weight);
  if (shown == null) return null;
  return SetLog(kg: Units.toKg(shown), amount: reps);
}

class WorkoutPage extends StatefulWidget {
  const WorkoutPage({super.key, required this.day, required this.exercises});

  static bool active = false;

  final ProgramDay day;
  final List<Exercise> exercises;

  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  static final _repository = TrainingRepository(AppDatabase.instance);

  final _weight = TextEditingController();
  final _amount = TextEditingController();

  late final RestTimer _timer;
  List<_Entry> _entries = const [];
  _Phase _phase = _Phase.lifting;
  int _index = 0;
  bool _loading = true;
  bool _busy = false;
  bool _fullScreen = false;
  String? _error;

  _Entry get _current => _entries[_index];

  bool get _unsaved =>
      _phase != _Phase.finished &&
      _entries.isNotEmpty &&
      _current.done.isNotEmpty &&
      !_current.saved;

  double get _progress {
    var total = 0;
    var done = 0;
    for (var i = 0; i < _entries.length; i++) {
      total += _entries[i].count;
      done += i < _index ? _entries[i].count : _entries[i].done.length;
    }
    return total == 0 ? 0 : done / total;
  }

  @override
  void initState() {
    super.initState();
    WorkoutPage.active = true;
    _timer = RestTimer(
      onSchedule: (end) =>
          RestNotifications.instance.schedule(end, fullScreen: _fullScreen),
      onCancel: RestNotifications.instance.cancel,
    )..addListener(_onTimer);
    _load();
  }

  @override
  void dispose() {
    WorkoutPage.active = false;
    _timer.removeListener(_onTimer);
    _timer.skip();
    _timer.dispose();
    _weight.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _onTimer() {
    if (_phase == _Phase.resting && !_timer.running) {
      setState(() => _phase = _Phase.lifting);
    }
  }

  Future<void> _load() async {
    final settings = SettingsStore.instance;
    await settings.loadUnits();
    _fullScreen = await settings.fullScreenRestAlert();

    final entries = <_Entry>[];
    for (final exercise in widget.exercises) {
      final sessions = await _repository.sessions(exercise.defId);
      entries.add(_Entry(exercise, sessions.isEmpty ? null : sessions.last));
    }
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
      if (entries.isEmpty) {
        _phase = _Phase.finished;
      } else {
        _prefill();
      }
    });
  }

  void _prefill() {
    final entry = _current;
    final previous = entry.done.lastOrNull ?? _lastSessionSet(entry);
    final kg = previous?.kg;
    _weight.text = kg == null ? '' : trimNumber(Units.fromKg(kg));
    _amount.text = previous?.amount == null ? '' : trimNumber(previous!.amount!);
    _error = null;
  }

  SetLog? _lastSessionSet(_Entry entry) {
    final sets = entry.last?.sets ?? const <SetLog>[];
    if (sets.isEmpty) return null;
    final index = entry.done.length;
    return sets[index < sets.length ? index : sets.length - 1];
  }

  Future<void> _saveCurrent() async {
    final entry = _current;
    if (entry.done.isEmpty || entry.saved) return;
    await _repository.logSession(entry.exercise.defId, entry.done);
    entry.saved = true;
  }

  void _moveOn({required bool rest, required _Entry from}) {
    if (from.saved) {
      if (_index == _entries.length - 1) {
        _phase = _Phase.finished;
        return;
      }
      _index++;
    }
    _prefill();
    if (rest) {
      _phase = _Phase.resting;
      _timer.start(restSeconds(from.exercise.rest));
    } else {
      _phase = _Phase.lifting;
    }
  }

  Future<void> _completeSet() async {
    if (_busy) return;
    final entry = _current;
    final kind = entry.exercise.kind;
    final set = parseSet(kind, _weight.text, _amount.text);
    if (set == null) {
      setState(
        () => _error = kind.usesWeight
            ? 'Enter the weight and ${kind.amountLabel.toLowerCase()}.'
            : 'Enter the ${kind.amountLabel.toLowerCase()}.',
      );
      return;
    }
    if ((set.kg ?? 0) > 1000) {
      setState(() => _error = 'That weight looks too high.');
      return;
    }

    _busy = true;
    entry.done.add(set);
    if (entry.done.length >= entry.count) await _saveCurrent();
    _busy = false;
    if (!mounted) return;
    setState(() => _moveOn(rest: true, from: entry));
  }

  Future<void> _skipExercise() async {
    if (_busy) return;
    _busy = true;
    final entry = _current;
    await _saveCurrent();
    _busy = false;
    if (!mounted) return;
    setState(() {
      entry.saved = true;
      _moveOn(rest: false, from: entry);
    });
  }

  Future<void> _confirmLeave() async {
    final choice = await showDialog<_Leave>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave workout?'),
        content: Text(
          'Your sets of ${_current.exercise.name} are not saved yet. '
          'Finished exercises are already saved.',
        ),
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
    if (choice == _Leave.save) await _saveCurrent();
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  String get _nextLabel {
    final entry = _current;
    return '${entry.exercise.name}  ·  '
        'set ${entry.done.length + 1} of ${entry.count}';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_unsaved,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.day.displayName),
          bottom: _loading
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(4),
                  child: LinearProgressIndicator(
                    value: _phase == _Phase.finished ? 1 : _progress,
                  ),
                ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : switch (_phase) {
                _Phase.lifting => _buildLifting(),
                _Phase.resting => RestView(timer: _timer, next: _nextLabel),
                _Phase.finished => _buildFinished(),
              },
      ),
    );
  }

  Widget _buildLifting() {
    final theme = Theme.of(context);
    final entry = _current;
    final exercise = entry.exercise;
    final kind = exercise.kind;
    final last = entry.last;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      children: [
        Text(
          'Exercise ${_index + 1} of ${_entries.length}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        Text(exercise.name, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
          'Target ${exercise.scheme}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (last != null)
          Text(
            'Last ${last.summary(kind)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        if (shouldAddWeight(kind, exercise.target, last))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Every set hit the top of the range. Try adding weight.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        const SizedBox(height: 32),
        Text(
          'Set ${entry.done.length + 1} of ${entry.count}',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        if (kind.usesWeight) ...[
          _Stepper(
            controller: _weight,
            label: 'Weight',
            suffix: Units.weight.label,
            step: Units.weight.label == 'lb' ? 5 : 2.5,
          ),
          const SizedBox(height: 16),
        ],
        _Stepper(
          controller: _amount,
          label: kind.amountLabel,
          step: kind == ExerciseKind.isometric ? 5 : 1,
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 24),
        FilledButton(onPressed: _completeSet, child: const Text('Done set')),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _skipExercise,
          child: const Text('Skip exercise'),
        ),
      ],
    );
  }

  Widget _buildFinished() {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Workout complete', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 16),
        for (final entry in _entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(entry.exercise.name),
            trailing: Text(
              entry.done.isEmpty ? 'Skipped' : '${entry.done.length} sets',
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.controller,
    required this.label,
    required this.step,
    this.suffix,
  });

  final TextEditingController controller;
  final String label;
  final double step;
  final String? suffix;

  void _shift(double delta) {
    final current = _parse(controller.text) ?? 0;
    final next = current + delta;
    controller.text = next <= 0 ? '' : trimNumber(next);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton.outlined(
          onPressed: () => _shift(-step),
          icon: const Icon(Icons.remove),
          tooltip: 'Less',
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: controller,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: label,
              suffixText: suffix,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 12),
        IconButton.outlined(
          onPressed: () => _shift(step),
          icon: const Icon(Icons.add),
          tooltip: 'More',
        ),
      ],
    );
  }
}
