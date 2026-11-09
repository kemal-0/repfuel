import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/log_session_sheet.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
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
  static final _settings = SettingsStore.instance;

  late String _name = widget.exercise.name;
  List<SessionLog> _sessions = const [];
  bool _perSet = true;
  bool _loading = true;

  ExerciseKind get _kind => widget.exercise.kind;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sessions = await _repository.sessions(widget.exercise.defId);
    final perSet = await _settings.volumeTracking();
    if (!mounted) return;
    setState(() {
      _sessions = [
        for (final session in sessions)
          if (session.top(_kind) != null) session,
      ];
      _perSet = perSet;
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

  Future<void> _log() async {
    final logged = await showLogSessionSheet(
      context: context,
      exercise: widget.exercise,
      last: _sessions.isEmpty ? null : _sessions.last,
      perSet: _perSet,
    );
    if (logged == null || !mounted) return;
    final key = dayKey(logged.day);
    var append = false;
    if (_sessions.any((session) => dayKey(session.day) == key)) {
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Already logged that day'),
          content: const Text('Add these sets, or replace what is there?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop('replace'),
              child: const Text('Replace'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop('add'),
              child: const Text('Add'),
            ),
          ],
        ),
      );
      if (choice == null) return;
      append = choice == 'add';
    }
    await _repository.logSession(
      widget.exercise.defId,
      logged.sets,
      day: logged.day,
      append: append,
    );
    await _load();
  }

  Future<void> _delete(SessionLog session) async {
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
              await _repository.logSession(
                widget.exercise.defId,
                session.sets,
                day: session.day,
              );
              await _load();
            },
          ),
        ),
      );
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('An exercise with that name exists')),
      );
    }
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _log,
        icon: const Icon(Icons.add),
        label: const Text('Log'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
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
                      emptyLabel: 'Log a session to start tracking',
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
                    ),
              ],
            ),
    );
  }
}
