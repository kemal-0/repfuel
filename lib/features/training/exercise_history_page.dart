import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:custom_tracker/shared/widgets/progress_chart.dart';
import 'package:flutter/material.dart';

class ExerciseHistoryPage extends StatefulWidget {
  const ExerciseHistoryPage({super.key, required this.exercise});

  final Exercise exercise;

  @override
  State<ExerciseHistoryPage> createState() => _ExerciseHistoryPageState();
}

class _ExerciseHistoryPageState extends State<ExerciseHistoryPage> {
  static final _repository = TrainingRepository(AppDatabase.instance);

  late String _name = widget.exercise.name;
  late double? _step = widget.exercise.weightStep;
  List<SessionLog> _sessions = const [];
  bool _loading = true;

  ExerciseKind get _kind => widget.exercise.kind;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sessions = await _repository.sessions(widget.exercise.defId);
    if (!mounted) return;
    setState(() {
      _sessions = [
        for (final session in sessions)
          if (session.top(_kind) != null) session,
      ];
      _loading = false;
    });
  }

  double? get _change {
    final tops = _sessions
        .map((session) => session.top(_kind))
        .whereType<double>()
        .toList();
    if (tops.length < 2) return null;
    return tops.last - tops.first;
  }

  Future<void> _delete(SessionLog session) async {
    final workout = await _repository.sessionWorkout(
      widget.exercise.defId,
      session.day,
    );
    await _repository.deleteSession(widget.exercise.defId, session.day);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Session removed'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await _repository.updateSession(
                widget.exercise.defId,
                session.day,
                session.sets,
                workoutId: workout,
              );
              await _load();
            },
          ),
        ),
      );
  }

  Future<void> _edit(SessionLog session) async {
    final sets = await showModalBottomSheet<List<SetLog>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EditSessionSheet(session: session, kind: _kind),
    );
    if (sets == null) return;
    if (sets.isEmpty) {
      await _delete(session);
      return;
    }
    await _repository.updateSession(widget.exercise.defId, session.day, sets);
    await _load();
  }

  Future<void> _rename() async {
    final controller = TextEditingController(text: _name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename exercise'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final renamed = await _repository.renameDef(widget.exercise.defId, name);
    if (!mounted) return;
    if (renamed) {
      setState(() => _name = name);
    } else {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('An exercise with that name exists')),
        );
    }
  }

  Future<void> _editStep() async {
    final current = _step ?? defaultWeightStep;
    final controller = TextEditingController(
      text: trimNumber(Units.fromKg(current)),
    );
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Weight step'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            suffixText: Units.weight.label,
            helperText: 'How much to add when every set hits the top',
            helperMaxLines: 2,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    final parsed = double.tryParse(value?.trim().replaceAll(',', '.') ?? '');
    if (parsed == null || parsed <= 0) return;
    final kg = Units.toKg(parsed);
    await _repository.setWeightStep(widget.exercise.defId, kg);
    if (mounted) setState(() => _step = kg);
  }

  Future<void> _deleteExercise() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $_name?'),
        content: Text(
          'This removes it from every training day and deletes '
          '${_sessions.length} logged '
          '${_sessions.length == 1 ? 'session' : 'sessions'}. '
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
    await _repository.deleteDef(widget.exercise.defId);
    if (mounted) Navigator.of(context).pop();
  }

  String _display(double? value) => value == null
      ? 'Nothing logged'
      : '${trimNumber(_kind.display(value))} ${_kind.chartUnit}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final change = _change;
    final current = _sessions.isEmpty ? null : _sessions.last.top(_kind);

    return Scaffold(
      appBar: AppBar(
        title: Text(_name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'rename') _rename();
              if (value == 'delete') _deleteExercise();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(
                value: 'delete',
                child: Text('Delete exercise and history'),
              ),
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
                  child: Row(
                    children: [
                      Text(
                        _display(current),
                        style: theme.textTheme.headlineMedium,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.exercise.scheme,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (change != null)
                        Text(
                          '${change > 0 ? '+' : ''}${trimNumber(_kind.display(change))} '
                          '${_kind.chartUnit}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: change >= 0
                                ? theme.colorScheme.primary
                                : theme.colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
                if (_kind.usesWeight)
                  ListTile(
                    leading: const Icon(Icons.trending_up),
                    title: Text(
                      'Goes up by '
                      '${trimNumber(Units.fromKg(_step ?? defaultWeightStep))} '
                      '${Units.weight.label}',
                    ),
                    subtitle: Text(
                      _step == null
                          ? 'Default step. Tap to set your own.'
                          : 'Suggested when every set hits the top',
                    ),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: _editStep,
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 220,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: ProgressChart(
                      points: [
                        for (final session in _sessions)
                          if (session.top(_kind) != null)
                            ProgressPoint(
                              session.day,
                              _kind.display(session.top(_kind)!),
                            ),
                      ],
                      unit: _kind.chartUnit,
                      stepped: _kind.usesWeight,
                      extendToToday: _kind.usesWeight,
                      emptyLabel: 'Complete a workout to start tracking',
                    ),
                  ),
                ),
                const Divider(height: 32),
                if (_sessions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('No entries yet')),
                  )
                else
                  for (final session in _sessions.reversed)
                    ListTile(
                      title: Text(session.summary(_kind)),
                      subtitle: Text(
                        session.volume(_kind) > 0
                            ? '${dayKey(session.day)}  ·  '
                                  '${formatVolume(_kind, session.volume(_kind))}'
                            : dayKey(session.day),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _delete(session),
                      ),
                      onTap: () => _edit(session),
                    ),
              ],
            ),
    );
  }
}

class _EditSessionSheet extends StatefulWidget {
  const _EditSessionSheet({required this.session, required this.kind});

  final SessionLog session;
  final ExerciseKind kind;

  @override
  State<_EditSessionSheet> createState() => _EditSessionSheetState();
}

class _EditSessionSheetState extends State<_EditSessionSheet> {
  late final List<(TextEditingController, TextEditingController)> _rows = [
    for (final set in widget.session.sets) _row(set.kg, set.amount),
  ];
  String? _error;

  (TextEditingController, TextEditingController) _row(
    double? kg,
    double? amount,
  ) => (
    TextEditingController(text: kg == null ? '' : trimNumber(Units.fromKg(kg))),
    TextEditingController(text: amount == null ? '' : trimNumber(amount)),
  );

  @override
  void dispose() {
    for (final (kg, amount) in _rows) {
      kg.dispose();
      amount.dispose();
    }
    super.dispose();
  }

  double? _parse(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.'));

  void _save() {
    final weighted = widget.kind.usesWeight;
    final sets = <SetLog>[];
    for (final (kg, amount) in _rows) {
      final weight = _parse(kg);
      final value = _parse(amount);
      if ((weighted && (weight == null || weight < 0)) ||
          (value != null && value < 0)) {
        setState(() => _error = 'Check the numbers in every set.');
        return;
      }
      sets.add(
        SetLog(kg: weighted ? Units.toKg(weight!) : null, amount: value),
      );
    }
    Navigator.of(context).pop(sets);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weighted = widget.kind.usesWeight;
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
          Text(
            'Edit ${dayKey(widget.session.day)}',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _rows.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 48,
                    child: Text(
                      'Set ${i + 1}',
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  if (weighted) ...[
                    Expanded(
                      child: TextField(
                        controller: _rows[i].$1,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Weight',
                          suffixText: Units.weight.label,
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: TextField(
                      controller: _rows[i].$2,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: widget.kind.amountLabel,
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    tooltip: 'Remove set',
                    onPressed: () => setState(() => _rows.removeAt(i)),
                  ),
                ],
              ),
            ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _save,
            child: Text(_rows.isEmpty ? 'Remove session' : 'Save'),
          ),
        ],
      ),
    );
  }
}
