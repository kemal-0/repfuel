import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/meal_name.dart';
import 'package:flutter/material.dart';

class MealNamesPage extends StatefulWidget {
  const MealNamesPage({super.key});

  @override
  State<MealNamesPage> createState() => _MealNamesPageState();
}

class _MealNamesPageState extends State<MealNamesPage> {
  static final _settings = SettingsStore.instance;
  List<String>? _names;

  @override
  void initState() {
    super.initState();
    _settings.mealNames().then((names) {
      if (mounted) setState(() => _names = [...names]);
    });
  }

  Future<void> _save() => _settings.setMealNames(_names!);

  Future<String?> _ask({String? initial}) {
    final controller = TextEditingController(text: initial ?? '');
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(initial == null ? 'Add meal' : 'Rename meal'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Pre-workout'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) Navigator.of(context).pop(name);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  bool _taken(String name, {int? except}) {
    final names = _names!;
    for (var i = 0; i < names.length; i++) {
      if (i != except && mealKey(names[i]) == mealKey(name)) return true;
    }
    return false;
  }

  Future<void> _add() async {
    final name = await _ask();
    if (name == null || _taken(name)) return;
    setState(() => _names!.add(displayMealName(name)));
    await _save();
  }

  Future<void> _rename(int index) async {
    final name = await _ask(initial: _names![index]);
    if (name == null || _taken(name, except: index)) return;
    setState(() => _names![index] = displayMealName(name));
    await _save();
  }

  Future<void> _remove(int index) async {
    setState(() => _names!.removeAt(index));
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final names = _names;
    return Scaffold(
      appBar: AppBar(title: const Text('Meals')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: names == null ? null : _add,
        icon: const Icon(Icons.add),
        label: const Text('Add meal'),
      ),
      body: names == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(
                    'These are offered when you log food, in this order. The '
                    'diary itself orders meals by when they were logged.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: names.length,
                    onReorderItem: (from, to) {
                      setState(() => names.insert(to, names.removeAt(from)));
                      _save();
                    },
                    itemBuilder: (context, index) => ListTile(
                      key: ValueKey(names[index]),
                      leading: const Icon(Icons.drag_handle),
                      title: Text(names[index]),
                      onTap: () => _rename(index),
                      trailing: IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: names.length <= 1
                            ? null
                            : () => _remove(index),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
