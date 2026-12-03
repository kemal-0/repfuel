import 'dart:async';

import 'package:custom_tracker/app/active_tab.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/day_edit_page.dart';
import 'package:custom_tracker/features/training/exercise_history_page.dart';
import 'package:custom_tracker/features/training/measurements_page.dart';
import 'package:custom_tracker/features/training/past_workouts_page.dart';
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
  List<ProgramDay> _week = const [];
  Map<int, int> _loggedToday = const {};
  bool _resumable = false;
  bool _finishedToday = false;
  bool _loading = true;

  int get _today => DateTime.now().weekday;

  DateTime _dateOf(int weekday) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day - now.weekday + weekday);
  }

  bool _isSwapped(ProgramDay day) =>
      _days.any((d) => d.id == day.id && d.weekday != day.weekday);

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
    final week = await _repository.schedule(_dateOf(1));
    final logged = await _repository.loggedOn(DateTime.now());
    final active = await _repository.activeWorkout();
    final finishedDay = await SettingsStore.instance.workoutFinishedDay();
    unawaited(HomeWidgets.sync());
    if (!mounted) return;
    setState(() {
      _program = program;
      _days = days;
      _week = week;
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
    for (final day in _week) {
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

  Future<void> _swapDay(ProgramDay day) async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                'Swap ${day.label} with',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: const Text(
                'Only this week. Your split stays the same.',
              ),
            ),
            for (final other in _week)
              if (other.weekday != day.weekday)
                ListTile(
                  leading: Text(
                    other.isRest ? '😴' : '🏋️',
                    style: const TextStyle(fontSize: 22),
                  ),
                  title: Text(
                    other.weekday == _today
                        ? '${other.label} (today)'
                        : other.label,
                  ),
                  subtitle: Text(other.isRest ? 'Rest' : other.displayName),
                  onTap: () => Navigator.of(context).pop(other.weekday),
                ),
            if (_week.any(_isSwapped))
              ListTile(
                leading: const Icon(Icons.undo),
                title: const Text('Undo all swaps this week'),
                onTap: () => Navigator.of(context).pop(0),
              ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    final touchesToday = choice == 0
        ? _week.any((d) => d.weekday == _today && _isSwapped(d))
        : choice == _today || day.weekday == _today;
    if (touchesToday && (_resumable || _finishedToday)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _resumable
                  ? "Finish or discard today's workout first"
                  : "Today's workout is already done",
            ),
          ),
        );
      return;
    }
    if (choice == 0) {
      await _repository.clearSwaps(_dateOf(1), _dateOf(7));
    } else {
      await _repository.swapDays(_dateOf(day.weekday), _dateOf(choice));
    }
    final diary = DiaryRepository(AppDatabase.instance);
    for (var weekday = _today; weekday <= 7; weekday++) {
      await diary.refreshGoal(_dateOf(weekday), create: weekday == _today);
    }
    SettingsStore.instance.notifyChanged();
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
            tooltip: 'Past workouts',
            icon: const Icon(Icons.history),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PastWorkoutsPage()),
              );
              await _load();
            },
          ),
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
                ..._week.map(_buildDay),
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
      key: ValueKey(day.weekday),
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
      subtitle: day.isRest && !_isSwapped(day)
          ? null
          : Text(
              [
                if (!day.isRest) '${day.exercises.length} exercises',
                if (_isSwapped(day)) 'Swapped this week',
              ].join('  ·  '),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.swap_vert),
            tooltip: 'Swap day',
            onPressed: () => _swapDay(day),
          ),
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: 'Edit day',
            onPressed: () => _editDay(_days.firstWhere((d) => d.id == day.id)),
          ),
        ],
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
