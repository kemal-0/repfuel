import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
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

  List<LiftPoint> _points = const [];
  bool _loading = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final points = await _repository.history(widget.exercise.id);
    if (!mounted) return;
    setState(() {
      _points = points;
      _loading = false;
    });
  }

  static String _trim(double value) => value == value.roundToDouble()
      ? value.round().toString()
      : value.toString();

  double? get _change {
    if (_points.length < 2) return null;
    return _points.last.kg - _points.first.kg;
  }

  Future<void> _logWeight() async {
    final controller = TextEditingController(
      text: _points.isEmpty ? '' : _trim(_points.last.kg),
    );
    final kg = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(widget.exercise.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Working weight for ${widget.exercise.scheme}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Weight',
                suffixText: 'kg',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(
                controller.text.replaceAll(',', '.'),
              );
              if (value == null || value <= 0 || value > 1000) return;
              Navigator.of(context).pop(value);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (kg == null) return;
    await _repository.logLift(widget.exercise.id, kg);
    _changed = true;
    await _load();
  }

  Future<void> _delete(LiftPoint point) async {
    await _repository.deleteLift(point.id);
    _changed = true;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final change = _change;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (_, _) {},
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.exercise.name),
          actions: [
            IconButton(
              icon: const Icon(Icons.check),
              tooltip: 'Done',
              onPressed: () => Navigator.of(context).pop(_changed),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _logWeight,
          icon: const Icon(Icons.add),
          label: const Text('Log weight'),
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
                          _points.isEmpty
                              ? 'No weight logged'
                              : '${_trim(_points.last.kg)} kg',
                          style: theme.textTheme.headlineMedium,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          widget.exercise.scheme,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        if (change != null)
                          Text(
                            '${change > 0 ? '+' : ''}${_trim(change)} kg',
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
                          for (final point in _points)
                            ProgressPoint(point.day, point.kg),
                        ],
                        unit: 'kg',
                        stepped: true,
                        extendToToday: true,
                        emptyLabel: 'Log a weight to start tracking',
                      ),
                    ),
                  ),
                  const Divider(height: 32),
                  if (_points.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('No entries yet')),
                    )
                  else
                    for (final point in _points.reversed)
                      ListTile(
                        title: Text('${_trim(point.kg)} kg'),
                        subtitle: Text(dayKey(point.day)),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(point),
                        ),
                      ),
                ],
              ),
      ),
    );
  }
}
