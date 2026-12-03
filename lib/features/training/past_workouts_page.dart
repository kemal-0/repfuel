import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/workout_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_format.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';

final _repository = TrainingRepository(AppDatabase.instance);

String _dayLabel(DateTime day) =>
    '${weekdayNames[day.weekday - 1]}, ${formatDay(day)}';

String _count(int value, String noun) => '$value $noun${value == 1 ? '' : 's'}';

class PastWorkoutsPage extends StatefulWidget {
  const PastWorkoutsPage({super.key});

  @override
  State<PastWorkoutsPage> createState() => _PastWorkoutsPageState();
}

class _PastWorkoutsPageState extends State<PastWorkoutsPage> {
  List<PastWorkout>? _workouts;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final workouts = await _repository.pastWorkouts();
    if (mounted) setState(() => _workouts = workouts);
  }

  Future<void> _open(PastWorkout past) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PastWorkoutPage(past: past)),
    );
    if (deleted == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final workouts = _workouts;
    return Scaffold(
      appBar: AppBar(title: const Text('Past workouts')),
      body: workouts == null
          ? const Center(child: CircularProgressIndicator())
          : workouts.isEmpty
          ? const Center(child: Text('No workouts yet'))
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 32),
              itemCount: workouts.length,
              itemBuilder: (context, index) {
                final past = workouts[index];
                final duration = past.duration;
                return ListTile(
                  leading: const EmojiBadge('🏋️'),
                  title: Text(past.name),
                  subtitle: Text(
                    [
                      _dayLabel(past.day),
                      if (duration != null) workoutSpan(duration),
                      _count(past.sets, 'set'),
                    ].join('  ·  '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(past),
                );
              },
            ),
    );
  }
}

class PastWorkoutPage extends StatefulWidget {
  const PastWorkoutPage({super.key, required this.past});

  final PastWorkout past;

  @override
  State<PastWorkoutPage> createState() => _PastWorkoutPageState();
}

class _PastWorkoutPageState extends State<PastWorkoutPage> {
  List<PastExercise>? _exercises;
  bool _volumeOn = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final exercises = await _repository.pastExercises(widget.past);
    final volumeOn = await SettingsStore.instance.volumeTracking();
    if (!mounted) return;
    setState(() {
      _exercises = exercises;
      _volumeOn = volumeOn;
    });
  }

  Future<void> _delete() async {
    final past = widget.past;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this workout?'),
        content: Text(
          'This deletes ${_count(past.sets, 'set')} from '
          '${formatDay(past.day)}, also from your exercise history. '
          'It cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _repository.deletePastWorkout(past);
    final settings = SettingsStore.instance;
    if (past.workout != null &&
        await settings.workoutFinishedDay() == dayKey(past.day)) {
      await settings.setWorkoutFinishedDay('');
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final past = widget.past;
    final exercises = _exercises;
    final duration = past.duration;
    final rested = Duration(seconds: past.workout?.restSeconds ?? 0);
    final totals = <ExerciseKind, double>{};
    for (final exercise in exercises ?? const <PastExercise>[]) {
      final volume = exercise.session.volume(exercise.kind);
      if (volume > 0) {
        totals[exercise.kind] = (totals[exercise.kind] ?? 0) + volume;
      }
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(past.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Delete workout',
            onPressed: _delete,
          ),
        ],
      ),
      body: exercises == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GradientCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _dayLabel(past.day),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (duration != null) ...[
                        Row(
                          children: [
                            HeroStat('Total', workoutSpan(duration)),
                            const SizedBox(width: 12),
                            HeroStat('Resting', workoutSpan(rested)),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: [
                          HeroStat('Exercises', '${exercises.length}'),
                          const SizedBox(width: 12),
                          HeroStat('Sets', '${past.sets}'),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                for (final exercise in exercises)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(exercise.name),
                    subtitle: Text(exercise.session.summary(exercise.kind)),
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
            ),
    );
  }
}
