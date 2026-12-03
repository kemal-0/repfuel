import 'dart:async';
import 'dart:math' as math;

import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/lock_screen.dart';
import 'package:custom_tracker/features/training/rest_timer.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/notifications.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:custom_tracker/shared/widgets/weight_picker.dart';
import 'package:flutter/material.dart';

enum _Phase { lifting, resting, finished }

class _Entry {
  _Entry(this.exercise, this.last, this.count);

  final Exercise exercise;
  final SessionLog? last;
  final int count;
  final done = <SetLog>[];
  bool closed = false;

  bool get isDone => done.length >= count;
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

String workoutSpan(Duration value) {
  final total = value.inSeconds < 0 ? 0 : value.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  if (hours > 0) return '${hours}h ${minutes}m';
  if (minutes > 0) {
    return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
  }
  return '${seconds}s';
}

String durationComparison(Duration duration, DurationHistory? history) {
  if (history == null) return 'No comparable history yet';
  final diff = duration - history.average;
  final verdict = diff.inSeconds.abs() < 60
      ? 'about the same as usual'
      : diff.isNegative
      ? '${workoutSpan(-diff)} shorter than usual'
      : '${workoutSpan(diff)} longer than usual';
  final count = history.count;
  return 'Average ${workoutSpan(history.average)} over $count saved '
      '${count == 1 ? 'workout' : 'workouts'}, this one was $verdict';
}

class WorkoutPage extends StatefulWidget {
  const WorkoutPage({super.key, required this.day});

  static bool active = false;

  final ProgramDay day;

  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  static final _repository = TrainingRepository(AppDatabase.instance);

  final _weight = TextEditingController();
  final _amount = TextEditingController();

  late final RestTimer _timer;
  Workout? _workout;
  int _restBase = 0;
  bool _settled = false;
  DateTime? _endedAt;
  DurationHistory? _history;
  bool _volumeOn = true;
  List<_Entry> _entries = const [];
  _Phase _phase = _Phase.lifting;
  int _index = 0;
  bool _loading = true;
  bool _busy = false;
  bool _fullScreen = false;
  String? _error;

  _Entry get _current => _entries[_index];

  double get _progress {
    var total = 0;
    var done = 0;
    for (final entry in _entries) {
      total += entry.count;
      done += math.min(entry.done.length, entry.count);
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
    unawaited(WorkoutLock.set(false));
    _release();
    _weight.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _release() {
    final workout = _workout;
    if (workout == null || _settled) return;
    if (_entries.every((entry) => entry.done.isEmpty)) {
      unawaited(_repository.discardWorkout(workout.id));
    } else {
      unawaited(
        _repository.setWorkoutRest(workout.id, _restBase + _timer.totalRested),
      );
    }
  }

  void _onTimer() {
    if (_phase == _Phase.resting && !_timer.running) {
      final workout = _workout;
      if (workout != null) {
        unawaited(
          _repository.setWorkoutRest(
            workout.id,
            _restBase + _timer.totalRested,
          ),
        );
      }
      setState(() => _phase = _Phase.lifting);
    }
  }

  Future<void> _load() async {
    final settings = SettingsStore.instance;
    await settings.loadUnits();
    _fullScreen = await settings.fullScreenRestAlert();
    _volumeOn = await settings.volumeTracking();

    final workout = await _repository.beginWorkout(widget.day);
    final logged = await _repository.workoutSets(workout.id);
    final entries = <_Entry>[];
    final seen = <int>{};
    for (final exercise in widget.day.exercises) {
      if (!seen.add(exercise.defId)) continue;
      final sessions = await _repository.sessions(
        exercise.defId,
        excludeWorkout: workout.id,
      );
      final entry = _Entry(
        exercise,
        sessions.lastOrNull,
        plannedSets(widget.day, exercise.defId),
      );
      entry.done.addAll(logged[exercise.defId] ?? const []);
      entries.add(entry);
    }
    if (!mounted) {
      _workout = workout;
      _entries = entries;
      _release();
      return;
    }
    _workout = workout;
    _restBase = workout.restSeconds;
    final first = entries.indexWhere((entry) => !entry.isDone);
    setState(() {
      _entries = entries;
      _loading = false;
      if (first < 0) {
        _phase = _Phase.finished;
      } else {
        _index = first;
        _prefill();
      }
    });
    unawaited(WorkoutLock.set(true));
    if (first < 0) unawaited(_enterSummary(reopened: true));
  }

  void _prefill() {
    final entry = _current;
    final previous = entry.done.lastOrNull ?? _lastSessionSet(entry);
    final suggested = entry.done.isEmpty ? _suggested(entry) : null;
    final kg = suggested ?? previous?.kg;
    _weight.text = kg == null ? '' : trimNumber(Units.fromKg(kg));
    _amount.text = suggested != null
        ? '${entry.exercise.target.min}'
        : previous?.amount == null
        ? ''
        : trimNumber(previous!.amount!);
    _error = null;
  }

  double? _suggested(_Entry entry) => suggestedWeight(
    entry.exercise.kind,
    entry.exercise.target,
    entry.last,
    entry.exercise.weightStep,
  );

  SetLog? _lastSessionSet(_Entry entry) {
    final sets = entry.last?.sets ?? const <SetLog>[];
    if (sets.isEmpty) return null;
    final index = entry.done.length;
    return sets[index < sets.length ? index : sets.length - 1];
  }

  void _moveOn({required bool rest, required _Entry from}) {
    if (from.closed) {
      final next = _entries.indexWhere(
        (entry) => !entry.isDone && !entry.closed,
        _index + 1,
      );
      if (next < 0) {
        _phase = _Phase.finished;
        unawaited(_enterSummary());
        return;
      }
      _index = next;
    }
    _prefill();
    if (rest) {
      _phase = _Phase.resting;
      _timer.start(restSeconds(from.exercise.rest));
    } else {
      _phase = _Phase.lifting;
    }
  }

  Future<void> _enterSummary({bool reopened = false}) async {
    final workout = _workout;
    if (workout == null) return;
    _endedAt =
        (reopened ? await _repository.lastSetAt(workout.id) : null) ??
        DateTime.now();
    await _repository.setWorkoutRest(
      workout.id,
      _restBase + _timer.totalRested,
    );
    final history = await _repository.durationHistory(
      workout.signature,
      excluding: workout.id,
    );
    if (mounted) setState(() => _history = history);
  }

  void _finishEarly() {
    if (_busy) return;
    setState(() => _phase = _Phase.finished);
    unawaited(_enterSummary());
  }

  Future<void> _save() async {
    final workout = _workout;
    if (workout == null || _busy) return;
    _busy = true;
    try {
      await _repository.saveWorkout(workout.id, now: _endedAt);
      await SettingsStore.instance.setWorkoutFinishedDay(workout.day);
    } finally {
      _busy = false;
    }
    _settled = true;
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _discard() async {
    final workout = _workout;
    if (workout == null || _busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard workout?'),
        content: const Text(
          'The sets from this workout are deleted and will not count '
          'towards your history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _busy = true;
    try {
      await _repository.discardWorkout(workout.id);
    } finally {
      _busy = false;
    }
    _settled = true;
    if (mounted) Navigator.of(context).pop(false);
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
    entry.closed = entry.isDone;
    try {
      await _repository.logWorkoutSets(
        _workout!,
        entry.exercise.defId,
        entry.done,
      );
    } catch (_) {
      entry.done.removeLast();
      entry.closed = false;
      if (mounted) {
        setState(() => _error = 'Could not save that set. Try again.');
      }
      return;
    } finally {
      _busy = false;
    }
    if (!mounted) return;
    setState(() => _moveOn(rest: true, from: entry));
  }

  void _skipExercise() {
    if (_busy) return;
    final entry = _current;
    setState(() {
      entry.closed = true;
      _moveOn(rest: false, from: entry);
    });
  }

  String get _nextLabel {
    final entry = _current;
    return '${entry.exercise.name}  ·  '
        'set ${entry.done.length + 1} of ${entry.count}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
      bottomNavigationBar: !_loading && _phase == _Phase.finished
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _discard,
                        child: const Text('Discard'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _save,
                        child: const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : switch (_phase) {
              _Phase.lifting => _buildLifting(),
              _Phase.resting => RestView(timer: _timer, next: _nextLabel),
              _Phase.finished => _buildFinished(),
            },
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
        GradientCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Exercise ${_index + 1} of ${_entries.length}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                exercise.name,
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _HeroChip('Target ${exercise.scheme}'),
                  if (last != null) _HeroChip('Last ${last.summary(kind)}'),
                ],
              ),
            ],
          ),
        ),
        if (_suggested(entry) case final next?)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Every set hit the top of the range last time. '
              'Try ${trimNumber(Units.fromKg(next))} ${Units.weight.label}.',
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
            weight: true,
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
        TextButton(
          onPressed: _finishEarly,
          child: const Text('Finish workout'),
        ),
      ],
    );
  }

  String _volumeLabel(_Entry entry) {
    final kind = entry.exercise.kind;
    final volume = SessionLog(
      day: DateTime.now(),
      sets: entry.done,
    ).volume(kind);
    return volume > 0 ? formatVolume(kind, volume) : 'No volume';
  }

  Widget _buildFinished() {
    final theme = Theme.of(context);
    final workout = _workout;
    final ended = _endedAt ?? DateTime.now();
    final duration = workout == null
        ? Duration.zero
        : ended.difference(workout.startedAt);
    final rested = Duration(seconds: _restBase + _timer.totalRested);
    final working = duration - rested;
    final sets = _entries.fold<int>(0, (sum, entry) => sum + entry.done.length);
    final totals = <ExerciseKind, double>{};
    for (final entry in _entries) {
      final kind = entry.exercise.kind;
      final volume = SessionLog(day: ended, sets: entry.done).volume(kind);
      if (volume > 0) totals[kind] = (totals[kind] ?? 0) + volume;
    }

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        GradientCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🏆', style: TextStyle(fontSize: 40)),
              const SizedBox(height: 8),
              Text(
                'Workout complete',
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  HeroStat('Total', workoutSpan(duration)),
                  const SizedBox(width: 12),
                  HeroStat('Working', workoutSpan(working)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  HeroStat('Resting', workoutSpan(rested)),
                  const SizedBox(width: 12),
                  HeroStat('Sets', '$sets'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SummaryRow('Duration', workoutSpan(duration)),
        const SizedBox(height: 4),
        Text(
          durationComparison(duration, _history),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const Divider(height: 32),
        for (final entry in _entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(entry.exercise.name),
            subtitle: _volumeOn && entry.done.isNotEmpty
                ? Text(_volumeLabel(entry))
                : null,
            trailing: Text(
              entry.done.isEmpty ? 'Skipped' : '${entry.done.length} sets',
            ),
          ),
        if (_volumeOn && totals.isNotEmpty) ...[
          const Divider(height: 32),
          for (final kind in totals.keys)
            SummaryRow(
              totals.length == 1
                  ? 'Total volume'
                  : 'Total ${kind.label.toLowerCase()}',
              formatVolume(kind, totals[kind]!),
            ),
        ],
      ],
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
    ),
  );
}

class HeroStat extends StatelessWidget {
  const HeroStat(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
            ),
          ),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

class SummaryRow extends StatelessWidget {
  const SummaryRow(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
          Text(value, style: theme.textTheme.titleMedium),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.controller,
    required this.label,
    required this.step,
    this.weight = false,
  });

  final TextEditingController controller;
  final String label;
  final double step;
  final bool weight;

  void _shift(double delta) {
    final current = _parse(controller.text) ?? 0;
    final next = current + delta;
    controller.text = next <= 0 ? '' : trimNumber(next);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        HoldButton(
          icon: Icons.remove,
          tooltip: 'Less',
          onStep: () => _shift(-step),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: weight
              ? WeightField(
                  controller: controller,
                  label: label,
                  scale: WeightScale.lifting,
                  textAlign: TextAlign.center,
                  border: const OutlineInputBorder(),
                )
              : TextField(
                  controller: controller,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: label,
                    border: const OutlineInputBorder(),
                  ),
                ),
        ),
        const SizedBox(width: 12),
        HoldButton(
          icon: Icons.add,
          tooltip: 'More',
          onStep: () => _shift(step),
        ),
      ],
    );
  }
}

class HoldButton extends StatefulWidget {
  const HoldButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onStep,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onStep;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> {
  static const _slowest = Duration(milliseconds: 250);
  static const _fastest = Duration(milliseconds: 40);

  Timer? _timer;

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _start() {
    widget.onStep();
    _schedule(_slowest);
  }

  void _schedule(Duration delay) {
    _timer = Timer(delay, () {
      widget.onStep();
      final next = Duration(
        microseconds: (delay.inMicroseconds * 0.85).round(),
      );
      _schedule(next < _fastest ? _fastest : next);
    });
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Listener(
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: Tooltip(
        message: widget.tooltip,
        child: Material(
          type: MaterialType.transparency,
          shape: CircleBorder(
            side: BorderSide(color: theme.colorScheme.outline),
          ),
          child: InkResponse(
            onTap: widget.onStep,
            onLongPress: _start,
            customBorder: const CircleBorder(),
            radius: 24,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(widget.icon, color: theme.colorScheme.primary),
            ),
          ),
        ),
      ),
    );
  }
}
