import 'package:custom_tracker/app/active_tab.dart';
import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/day_edit_page.dart';
import 'package:custom_tracker/features/training/exercise_history_page.dart';
import 'package:custom_tracker/features/training/measurements_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_key.dart';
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
    if (!mounted) return;
    setState(() {
      _program = program;
      _days = days;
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
                          : 'Ends ${dayKey(endDate!)}',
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

  Future<void> _openHistory(Exercise exercise) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExerciseHistoryPage(exercise: exercise),
      ),
    );
    await _load();
  }

  Future<void> _clearSplit() async {
    final (exercises, logs) = await _repository.splitStats();
    if (!mounted) return;

    if (exercises == 0 && logs == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nothing to clear')),
      );
      return;
    }

    var resetNames = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Clear split?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This deletes $exercises '
                '${exercises == 1 ? 'exercise' : 'exercises'} and '
                '$logs logged ${logs == 1 ? 'weight' : 'weights'}. '
                'Your whole lifting progression goes with it and cannot '
                'be recovered.',
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: resetNames,
                onChanged: (value) =>
                    setLocal(() => resetNames = value ?? true),
                title: const Text('Also reset day names'),
                subtitle: const Text('Turns every day back into a rest day'),
              ),
              Text(
                'Export a backup first if you might want this back.',
                style: Theme.of(context).textTheme.bodySmall,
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
              child: const Text('Clear'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;

    await _repository.clearSplit(resetDayNames: resetNames);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Split cleared')));
  }

  Future<void> _editDay(ProgramDay day) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => DayEditPage(day: day)),
    );
    await _load();
  }

  static String _trim(double value) => value == value.roundToDouble()
      ? value.round().toString()
      : value.toString();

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
            },
            itemBuilder: (context) => const [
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
                const Divider(height: 24),
                ..._days.map(_buildDay),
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
              day.isRest ? 'Rest' : day.name,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      subtitle: day.isRest
          ? null
          : Text('${day.exercises.length} exercises'),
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
                exercise.lastChanged == null
                    ? exercise.scheme
                    : '${exercise.scheme}  ·  since '
                          '${dayKey(exercise.lastChanged!)}',
              ),
              trailing: Text(
                exercise.currentKg == null
                    ? 'set kg'
                    : '${_trim(exercise.currentKg!)} kg',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: exercise.currentKg == null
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
