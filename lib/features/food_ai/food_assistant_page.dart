import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/features/food_ai/data/food_ai_repository.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/widgets/ai_status.dart';
import 'package:flutter/material.dart';

class FoodAssistantPage extends StatefulWidget {
  const FoodAssistantPage({super.key});

  @override
  State<FoodAssistantPage> createState() => _FoodAssistantPageState();
}

class _FoodAssistantPageState extends State<FoodAssistantPage> {
  static final _foods = FoodSearchRepository(AppDatabase.instance);
  static final _repository = FoodAiRepository(AppDatabase.instance);

  final _request = TextEditingController();
  FoodAssistantReply? _reply;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _request.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final request = _request.text.trim();
    if (request.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _reply = null;
    });
    try {
      final reply = await const FoodAi().askAboutFoods(
        request,
        await _foods.allFoods(),
      );
      if (!mounted) return;
      setState(() {
        _reply = reply;
        _loading = false;
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  Future<void> _apply() async {
    final changes = _reply?.changes ?? const <FoodChange>[];
    final selected = changes.where((change) => change.selected).length;
    if (selected == 0) return;
    final correctPast = await _askCorrectPast(changes);
    if (correctPast == null || !mounted) return;
    await _repository.applyChanges(changes, correctPast: correctPast);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Applied $selected ${selected == 1 ? 'change' : 'changes'}'),
      ),
    );
    Navigator.of(context).pop(true);
  }

  Future<bool?> _askCorrectPast(List<FoodChange> changes) async {
    var count = 0;
    for (final change in changes) {
      final food = change.food;
      final current = change.current;
      if (!change.selected ||
          change.action != FoodChangeAction.update ||
          food == null ||
          current == null) {
        continue;
      }
      if (food.caloriesPer100g != current.caloriesPer100g ||
          food.proteinPer100g != current.proteinPer100g ||
          food.carbsPer100g != current.carbsPer100g ||
          food.fatPer100g != current.fatPer100g) {
        count += await _repository.entryCount(current.id!);
      }
    }
    if (count == 0 || !mounted) return false;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Fix past entries too?'),
        content: Text(
          'These foods are in $count logged '
          '${count == 1 ? 'entry' : 'entries'}. If the old numbers were '
          'wrong, apply the correction to them. Otherwise only new entries '
          'use these numbers.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('New entries only'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Apply to past'),
          ),
        ],
      ),
    );
  }

  static String _macros(double kcal, double p, double c, double f) =>
      '${kcal.round()} kcal  ·  P ${p.round()}  C ${c.round()}  F ${f.round()}';

  String _title(FoodChange change) => switch (change.action) {
    FoodChangeAction.add => 'Add ${change.food!.name}',
    FoodChangeAction.update => 'Update ${change.current!.name}',
    FoodChangeAction.delete => 'Delete ${change.current!.name}',
  };

  String _detail(FoodChange change) {
    final current = change.current;
    final food = change.food;
    final before = current == null
        ? null
        : _macros(
            current.caloriesPer100g,
            current.proteinPer100g,
            current.carbsPer100g,
            current.fatPer100g,
          );
    final after = food == null
        ? null
        : _macros(
            food.caloriesPer100g,
            food.proteinPer100g,
            food.carbsPer100g,
            food.fatPer100g,
          );
    return switch (change.action) {
      FoodChangeAction.add => after!,
      FoodChangeAction.update =>
        food!.name == current!.name
            ? '$before\n$after'
            : 'Renamed to ${food.name}\n$before\n$after',
      FoodChangeAction.delete => '$before\nLogged entries keep their numbers',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reply = _reply;
    final changes = reply?.changes ?? const <FoodChange>[];
    final selected = changes.where((change) => change.selected).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Ask about my foods')),
      bottomNavigationBar: changes.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: selected == 0 ? null : _apply,
                  child: Text('Apply $selected'),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _request,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Find duplicates, or check for wrong protein values',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _loading ? null : _ask,
            child: const Text('Ask'),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: AiStatus()),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (reply != null && reply.comment.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(reply.comment, style: theme.textTheme.bodyMedium),
            ),
          for (final change in changes)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              isThreeLine: true,
              value: change.selected,
              title: Text(_title(change)),
              subtitle: Text(_detail(change)),
              onChanged: (value) =>
                  setState(() => change.selected = value ?? false),
            ),
        ],
      ),
    );
  }
}
