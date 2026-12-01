import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/features/food_ai/data/food_ai_repository.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/models/food.dart';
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
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Applied $selected ${selected == 1 ? 'change' : 'changes'}',
          ),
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

  static String _macros(Food food) =>
      '${food.caloriesPer100g.round()} kcal  ·  P ${food.proteinPer100g.round()}'
      '  C ${food.carbsPer100g.round()}  F ${food.fatPer100g.round()}'
      '  per 100 ${food.basis.label}';

  static String _name(Food food) =>
      '${food.category?.emoji ?? ''} ${food.displayName}'.trim();

  List<String> _detail(FoodChange change) {
    final current = change.current;
    final food = change.food;
    switch (change.action) {
      case FoodChangeAction.add:
        return [
          if (change.parentName != null) 'Variation of ${change.parentName}',
          if (food!.category != null) food.category!.label,
          _macros(food),
          if (food.cupGrams != null) '1 cup = ${food.cupGrams!.round()} g',
        ];
      case FoodChangeAction.delete:
        return [_macros(current!), 'Logged entries keep their numbers'];
      case FoodChangeAction.update:
        final lines = <String>[];
        if (food!.displayName != current!.displayName) {
          lines.add('Name: ${current.displayName} → ${food.displayName}');
        }
        if (food.category != current.category) {
          lines.add(
            'Category: ${current.category?.label ?? 'none'} → '
            '${food.category?.label ?? 'none'}',
          );
        }
        if (_macros(food) != _macros(current)) {
          lines.add('Was ${_macros(current)}');
          lines.add('Now ${_macros(food)}');
        }
        if (food.cupGrams != current.cupGrams) {
          lines.add('1 cup = ${food.cupGrams?.round() ?? '-'} g');
        }
        return lines.isEmpty ? ['Micronutrients only'] : lines;
    }
  }

  Widget _section(
    ThemeData theme,
    String title,
    IconData icon,
    Color color,
    List<FoodChange> changes,
  ) {
    if (changes.isEmpty) return const SizedBox.shrink();
    final all = changes.every((change) => change.selected);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: color.withValues(alpha: 0.14),
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
              child: Row(
                children: [
                  Icon(icon, color: color, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$title  ·  ${changes.length}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      for (final change in changes) {
                        change.selected = !all;
                      }
                    }),
                    child: Text(all ? 'None' : 'All'),
                  ),
                ],
              ),
            ),
            for (final change in changes)
              CheckboxListTile(
                value: change.selected,
                title: Text(
                  _name(change.food ?? change.current!),
                  style: theme.textTheme.titleSmall,
                ),
                subtitle: Text(_detail(change).join('\n')),
                onChanged: (value) =>
                    setState(() => change.selected = value ?? false),
              ),
          ],
        ),
      ),
    );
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
              hintText:
                  'Sort my foods into categories, add a cooked variant of rice, '
                  'find duplicates',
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
          _section(
            theme,
            'New foods',
            Icons.add_circle_outline,
            Colors.green.shade600,
            [
              for (final change in changes)
                if (change.action == FoodChangeAction.add) change,
            ],
          ),
          _section(
            theme,
            'Edits',
            Icons.edit_outlined,
            theme.colorScheme.primary,
            [
              for (final change in changes)
                if (change.action == FoodChangeAction.update) change,
            ],
          ),
          _section(
            theme,
            'Deletions',
            Icons.delete_outline,
            theme.colorScheme.error,
            [
              for (final change in changes)
                if (change.action == FoodChangeAction.delete) change,
            ],
          ),
        ],
      ),
    );
  }
}
