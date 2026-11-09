import 'package:custom_tracker/features/weight/data/weight_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_format.dart';
import 'package:custom_tracker/shared/models/weight_entry.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/material.dart';

class WeightHistoryPage extends StatefulWidget {
  const WeightHistoryPage({super.key});

  @override
  State<WeightHistoryPage> createState() => _WeightHistoryPageState();
}

class _WeightHistoryPageState extends State<WeightHistoryPage> {
  static final _repository = WeightRepository(AppDatabase.instance);

  List<WeightEntry> _entries = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final entries = await _repository.all();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  Future<void> _edit(WeightEntry entry) async {
    final controller = TextEditingController(
      text: Units.fromKg(entry.kg).toStringAsFixed(1),
    );
    final kg = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(formatDay(entry.loggedAt)),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Weight',
            suffixText: Units.weight.label,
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
              if (Units.toKg(value) > 500) return;
              Navigator.of(context).pop(Units.toKg(value));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (kg == null || entry.id == null) return;
    await _repository.update(entry.id!, kg);
    await _load();
  }

  Future<void> _delete(WeightEntry entry) async {
    if (entry.id == null) return;
    await _repository.remove(entry.id!);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted ${formatDay(entry.loggedAt)}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await _repository.restore(entry);
              await _load();
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Weight history')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _entries.isEmpty
          ? const Center(child: Text('No weigh-ins yet'))
          : ListView.builder(
              itemCount: _entries.length,
              itemBuilder: (context, index) {
                final entry = _entries[index];
                return ListTile(
                  title: Text(formatDay(entry.loggedAt)),
                  subtitle: Text(
                    '${Units.fromKg(entry.kg).toStringAsFixed(1)} '
                    '${Units.weight.label}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Delete',
                    onPressed: () => _delete(entry),
                  ),
                  onTap: () => _edit(entry),
                );
              },
            ),
    );
  }
}
