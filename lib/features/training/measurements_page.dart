import 'package:custom_tracker/features/training/data/measurements_repository.dart';
import 'package:custom_tracker/features/training/measurement_history_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/material.dart';

class MeasurementsPage extends StatefulWidget {
  const MeasurementsPage({super.key});

  @override
  State<MeasurementsPage> createState() => _MeasurementsPageState();
}

class _MeasurementsPageState extends State<MeasurementsPage> {
  static final _repository = MeasurementsRepository(AppDatabase.instance);

  List<MeasurementType> _types = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final types = await _repository.types();
    if (!mounted) return;
    setState(() {
      _types = types;
      _loading = false;
    });
  }

  Future<void> _log(MeasurementType type) async {
    final controller = TextEditingController(
      text: type.latest == null
          ? ''
          : Units.fromCm(type.latest!).toStringAsFixed(1),
    );
    final cm = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(type.name),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Measurement',
            suffixText: Units.length.label,
          ),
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
              if (value == null || value <= 0) return;
              if (Units.toCm(value) > 400) return;
              Navigator.of(context).pop(Units.toCm(value));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (cm == null) return;
    await _repository.log(type.id, cm);
    await _load();
  }

  Future<void> _openHistory(MeasurementType type) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => MeasurementHistoryPage(type: type),
      ),
    );
    await _load();
  }

  Future<void> _addType() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New measurement'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.text,
          decoration: const InputDecoration(
            labelText: 'Name',
            hintText: 'Forearm, calf, wrist...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().isEmpty) return;
              Navigator.of(context).pop(controller.text.trim());
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (name == null) return;
    await _repository.addType(name);
    await _load();
  }

  Future<void> _deleteType(MeasurementType type) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${type.name}?'),
        content: const Text('Its whole history goes with it.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _repository.deleteType(type.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Measurements')),
      floatingActionButton: FloatingActionButton(
        onPressed: _addType,
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    'Use + to record a new value, or tap a measurement to edit '
                    'its history. One value per day per measurement.',
                  ),
                ),
                const Divider(),
                ..._types.map(
                  (type) => ListTile(
                    title: Text(type.name),
                    subtitle: Text(
                      type.latestDay == null
                          ? 'Never logged'
                          : 'Last ${dayKey(type.latestDay!)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          type.latest == null
                              ? '-'
                              : '${Units.fromCm(type.latest!).toStringAsFixed(1)} '
                                    '${Units.length.label}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add),
                          tooltip: 'Log value',
                          onPressed: () => _log(type),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _deleteType(type),
                        ),
                      ],
                    ),
                    onTap: () => _openHistory(type),
                  ),
                ),
              ],
            ),
    );
  }
}
