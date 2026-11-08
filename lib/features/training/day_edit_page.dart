import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:flutter/material.dart';

class DayEditPage extends StatefulWidget {
  const DayEditPage({super.key, required this.day});

  final ProgramDay day;

  @override
  State<DayEditPage> createState() => _DayEditPageState();
}

class _DayEditPageState extends State<DayEditPage> {
  static final _repository = TrainingRepository(AppDatabase.instance);

  late final _nameController = TextEditingController(text: widget.day.name);

  List<Exercise> _exercises = const [];
  List<ProgramDay> _allDays = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final days = await _repository.days();
    if (!mounted) return;
    final day = days.firstWhere(
      (candidate) => candidate.id == widget.day.id,
      orElse: () => widget.day,
    );
    setState(() {
      _allDays = days;
      _exercises = day.exercises;
      _loading = false;
    });
  }

  Future<void> _saveName() async {
    await _repository.renameDay(widget.day.id, _nameController.text);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Saved')));
  }

  Future<void> _exerciseDialog({Exercise? existing}) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final setsController = TextEditingController(
      text: (existing?.sets ?? 3).toString(),
    );
    final repsController = TextEditingController(
      text: (existing?.reps ?? 8).toString(),
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'Add exercise' : 'Edit exercise'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: existing == null,
              keyboardType: TextInputType.text,
              decoration: const InputDecoration(labelText: 'Exercise'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: setsController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Sets'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: repsController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Reps'),
                  ),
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
            onPressed: () {
              if (nameController.text.trim().isEmpty) return;
              Navigator.of(context).pop(true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved != true) return;

    final sets = int.tryParse(setsController.text.trim()) ?? 3;
    final reps = int.tryParse(repsController.text.trim()) ?? 8;

    if (existing == null) {
      await _repository.addExercise(
        dayId: widget.day.id,
        name: nameController.text,
        sets: sets,
        reps: reps,
      );
    } else {
      await _repository.updateExercise(
        id: existing.id,
        name: nameController.text,
        sets: sets,
        reps: reps,
      );
    }
    await _load();
  }

  Future<void> _delete(Exercise exercise) async {
    final logs = await _repository.liftCountFor(exercise.id);
    if (!mounted) return;

    if (logs > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete ${exercise.name}?'),
          content: Text(
            'This exercise has $logs logged '
            '${logs == 1 ? 'weight' : 'weights'}. Deleting it removes that '
            'progression permanently - it cannot be undone.',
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
    }

    await _repository.deleteExercise(exercise.id);
    await _load();
  }

  Future<void> _move(Exercise exercise) async {
    final target = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('Move to which day?'),
            ),
            for (final day in _allDays)
              if (day.id != widget.day.id)
                ListTile(
                  title: Text(day.label),
                  subtitle: Text(day.isRest ? 'Rest' : day.name),
                  onTap: () => Navigator.of(context).pop(day.id),
                ),
          ],
        ),
      ),
    );
    if (target == null) return;
    await _repository.moveExercise(exercise.id, target);
    await _load();
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    final list = [..._exercises];
    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);
    setState(() => _exercises = list);
    await _repository.reorder(
      widget.day.id,
      list.map((exercise) => exercise.id).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.day.label)),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _exerciseDialog(),
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    controller: _nameController,
                    keyboardType: TextInputType.text,
                    onSubmitted: (_) => _saveName(),
                    decoration: InputDecoration(
                      labelText: 'Day name',
                      helperText: 'Leave empty to make it a rest day',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.check),
                        onPressed: _saveName,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _exercises.isEmpty
                      ? const Center(child: Text('No exercises yet'))
                      : ReorderableListView.builder(
                          padding: const EdgeInsets.only(bottom: 96),
                          itemCount: _exercises.length,
                          onReorderItem: _onReorder,
                          itemBuilder: (context, index) {
                            final exercise = _exercises[index];
                            return ListTile(
                              key: ValueKey(exercise.id),
                              leading: ReorderableDragStartListener(
                                index: index,
                                child: const Icon(Icons.drag_handle),
                              ),
                              title: Text(exercise.name),
                              subtitle: Text(exercise.scheme),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.swap_horiz),
                                    tooltip: 'Move to another day',
                                    onPressed: () => _move(exercise),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () => _delete(exercise),
                                  ),
                                ],
                              ),
                              onTap: () => _exerciseDialog(existing: exercise),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
