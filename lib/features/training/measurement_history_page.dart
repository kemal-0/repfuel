import 'package:custom_tracker/features/training/data/measurements_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_format.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/material.dart';

class MeasurementHistoryPage extends StatefulWidget {
  const MeasurementHistoryPage({super.key, required this.type});

  final MeasurementType type;

  @override
  State<MeasurementHistoryPage> createState() => _MeasurementHistoryPageState();
}

class _MeasurementHistoryPageState extends State<MeasurementHistoryPage> {
  static final _repository = MeasurementsRepository(AppDatabase.instance);

  List<MeasurementRecord> _records = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final records = await _repository.records(widget.type.id);
    if (!mounted) return;
    setState(() {
      _records = records;
      _loading = false;
    });
  }

  Future<void> _edit(MeasurementRecord record) async {
    final controller = TextEditingController(
      text: Units.fromCm(record.cm).toStringAsFixed(1),
    );
    final cm = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(formatDay(record.date)),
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
    await _repository.update(record.id, cm);
    await _load();
  }

  Future<void> _delete(MeasurementRecord record) async {
    await _repository.remove(record.id);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted ${formatDay(record.date)}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await _repository.restore(record);
              await _load();
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.type.name)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _records.isEmpty
          ? const Center(child: Text('No measurements yet'))
          : ListView.builder(
              itemCount: _records.length,
              itemBuilder: (context, index) {
                final record = _records[index];
                return ListTile(
                  title: Text(formatDay(record.date)),
                  subtitle: Text(
                    '${Units.fromCm(record.cm).toStringAsFixed(1)} '
                    '${Units.length.label}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Delete',
                    onPressed: () => _delete(record),
                  ),
                  onTap: () => _edit(record),
                );
              },
            ),
    );
  }
}
