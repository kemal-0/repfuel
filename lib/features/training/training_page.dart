import 'dart:async';

import 'package:custom_tracker/app/active_tab.dart';
import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/day_edit_page.dart';
import 'package:custom_tracker/features/training/exercise_history_page.dart';
import 'package:custom_tracker/features/training/measurements_page.dart';
import 'package:custom_tracker/features/training/split_import_page.dart';
import 'package:custom_tracker/features/training/workout_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_format.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/home_widgets.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';

class TrainingPage extends StatefulWidget {
  const TrainingPage({super.key});

  @override
  State<TrainingPage> createState() => _TrainingPageState();
}

class _TrainingPageState extends State<TrainingPage> {
  static final _repository = TrainingRepository(AppDatabase.instance);

  Program _program = const Program(name: 'My split');
  List<ProgramDay> _days = const [];
  Map<int, int> _loggedToday = const {};
  bool _resumable = false;
  bool _finishedToday = false;
  bool _loading = true;

  int get _today => DateTime.now().weekday;

  void _onTabChanged() {
    if (activeTab.value == trainingTab) _load();
  }

  @override
  void initState() {
    super.initState();
    activeTab.addListener(_onTabChanged);
    _load();
  }

  @override
  void dispose() {
    activeTab.removeListener(_onTabChanged);
    super.dispose();
  }

  Future<void> _load() async {
    final program = await _repository.program();
    final days = await _repository.days();
    final logged = await _repository.loggedOn(DateTime.now());
    final active = await _repository.activeWorkout();
    final finishedDay = await SettingsStore.instance.workoutFinishedDay();
    unawaited(HomeWidgets.sync());
    if (!mounted) return;
    setState(() {
      _program = program;
      _days = days;
      _loggedToday = logged;
      _resumable = active != null && active.day == dayKey(DateTime.now());
      _finishedToday = finishedDay == dayKey(DateTime.now());
      _loading = false;
    });
  }

  Future<void> _editProgram() async {
    final nameController = TextEditingController(text: _program.name);
    var endDate = _program.endDate;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Program'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                keyboardType: TextInputType.text,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      endDate == null
                          ? 'No end date'
                          : 'Ends ${formatDay(endDate!)}',
                    ),
                  ),
                  if (endDate != null)
                    IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setLocal(() => endDate = null),
                    ),
                  TextButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: endDate ?? DateTime.now(),
                        firstDate: DateTime.now().subtract(
                          const Duration(days: 365),
                        ),
                        lastDate: DateTime.now().add(
                          const Duration(days: 1095),
                        ),
                      );
                      if (picked != null) setLocal(() => endDate = picked);
                    },
                    child: const Text('Pick'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;

    await _repository.saveProgram(
      Program(name: nameController.text.trim(), endDate: endDate),
    );
    await _load();
  }

  ProgramDay? get _todayDay {
    for (final day in _days) {
      if (day.weekday == _today && day.exercises.isNotEmpty) return day;
    }
    return null;
  }

  Future<void> _startWorkout(ProgramDay day) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => WorkoutPage(day: day)));
    await _load();
  }

  Future<void> _openHistory(Exercise exercise) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExerciseHistoryPage(exercise: exercise),
      ),
    );
    await _load();
  }

  Future<void> _clearSplit() async {
    final exercises = await _repository.exerciseCount();
    if (!mounted) return;

    if (exercises == 0) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Nothing to clear')));
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear split?'),
        content: Text(
          'This removes $exercises '
          '${exercises == 1 ? 'exercise' : 'exercises'} from your '
          'split. Logged history is kept and comes back when you add '
          'the same exercise again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await _repository.clearSplit(resetDayNames: true);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Split cleared')));
  }

  Future<void> _importSplit() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const SplitImportPage()));
    await _load();
  }

  Future<void> _editDay(ProgramDay day) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => DayEditPage(day: day)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final daysLeft = _program.daysLeft;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Training'),
        centerTitle: true,
        backgroundColor: theme.colorScheme.surface,
        actions: [
          IconButton(
            tooltip: 'Measurements',
            icon: const Icon(Icons.straighten),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const MeasurementsPage()),
              );
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'clear') _clearSplit();
              if (value == 'import') _importSplit();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'import', child: Text('Import split')),
              PopupMenuItem(value: 'clear', child: Text('Clear split')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: InkWell(
                    onTap: _editProgram,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _program.name,
                                  style: theme.textTheme.headlineSmall,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  daysLeft == null
                                      ? 'No end date'
                                      : daysLeft >= 0
                                      ? '$daysLeft days left'
                                      : 'Ended ${-daysLeft} days ago',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: daysLeft != null && daysLeft < 0
                                        ? theme.colorScheme.error
                                        : theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.edit_outlined),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_todayDay != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: _buildTodayHero(_todayDay!),
                  ),
                const Divider(height: 24),
                ..._days.map(_buildDay),
              ],
            ),
    );
  }

  Widget _buildTodayHero(ProgramDay day) {
    final theme = Theme.of(context);
    final remaining = remainingExercises(day, _loggedToday);
    final done = !_resumable && (remaining.isEmpty || _finishedToday);
    final resuming =
        _resumable ||
        day.exercises.any((e) => _loggedToday.containsKey(e.defId));
    final white = theme.textTheme.bodyMedium?.copyWith(color: Colors.white);
    return GradientCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            day.isRest ? 'Today · rest day' : 'Today',
            style: white?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            day.displayName,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            day.isRest
                ? 'Recover well. Eat, sleep, walk.'
                : '${day.exercises.length} exercises · '
                      '${day.exercises.fold<int>(0, (sum, e) => sum + e.sets)} sets',
            style: white,
          ),
          if (!day.isRest) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: theme.colorScheme.primary,
                  disabledBackgroundColor: Colors.white.withValues(alpha: 0.3),
                  disabledForegroundColor: Colors.white,
                ),
                onPressed: done ? null : () => _startWorkout(day),
                icon: Icon(done ? Icons.check : Icons.play_arrow),
                label: Text(
                  done
                      ? 'Workout done today'
                      : resuming
                      ? 'Continue workout'
                      : 'Start workout',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDay(ProgramDay day) {
    final theme = Theme.of(context);
    final isToday = day.weekday == _today;

    return ExpansionTile(
      initiallyExpanded: isToday,
      shape: const Border(),
      collapsedShape: const Border(),
      leading: isToday
          ? Icon(Icons.today, color: theme.colorScheme.primary)
          : const Icon(Icons.circle_outlined, size: 20),
      title: Row(
        children: [
          Text(
            day.label,
            style: theme.textTheme.titleMedium?.copyWith(
              color: isToday ? theme.colorScheme.primary : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              day.displayName,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      subtitle: day.isRest ? null : Text('${day.exercises.length} exercises'),
      trailing: IconButton(
        icon: const Icon(Icons.tune),
        tooltip: 'Edit day',
        onPressed: () => _editDay(day),
      ),
      children: [
        if (day.exercises.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(32, 0, 16, 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Nothing planned'),
            ),
          )
        else
          ...day.exercises.map(
            (exercise) => ListTile(
              contentPadding: const EdgeInsets.only(left: 32, right: 16),
              title: Text(exercise.name),
              subtitle: Text(
                [
                  exercise.scheme,
                  if (exercise.rest != null)
                    'Rest ${exercise.rest!.clockLabel}',
                  if (exercise.lastChanged != null)
                    'since ${formatDay(exercise.lastChanged!)}',
                ].join('  ·  '),
              ),
              trailing: Text(
                exercise.current == null
                    ? '—'
                    : '${trimNumber(exercise.kind.display(exercise.current!))} '
                          '${exercise.kind.chartUnit}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: exercise.current == null
                      ? theme.colorScheme.outline
                      : theme.colorScheme.primary,
                ),
              ),
              onTap: () => _openHistory(exercise),
            ),
          ),
      ],
    );
  }
}
