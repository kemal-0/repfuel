import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/features/food_ai/meal_review_page.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/features/food_search/data/off_api.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/widgets/ai_status.dart';
import 'package:flutter/material.dart';

class DescribeMealPage extends StatefulWidget {
  const DescribeMealPage({
    super.key,
    required this.loggedAt,
    required this.meal,
  });

  final DateTime loggedAt;
  final String meal;

  @override
  State<DescribeMealPage> createState() => _DescribeMealPageState();
}

class _DescribeMealPageState extends State<DescribeMealPage> {
  static final _foods = FoodSearchRepository(
    const OffApi(),
    AppDatabase.instance,
  );

  final _text = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _estimate() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await const FoodAi().describeMeal(
        text,
        await _foods.allFoods(),
      );
      if (!mounted) return;
      setState(() => _loading = false);
      if (items.isEmpty) {
        setState(() => _error = 'No food recognised in that description.');
        return;
      }
      final logged = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => MealReviewPage(
            items: items,
            loggedAt: widget.loggedAt,
            meal: widget.meal,
          ),
        ),
      );
      if (logged == true && mounted) Navigator.of(context).pop(true);
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Describe your meal')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: FilledButton(
            onPressed: _loading ? null : _estimate,
            child: const Text('Estimate'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 5,
            maxLines: 12,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText:
                  'Two eggs, a slice of toast with butter and a big glass of milk',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Foods you have saved are matched by name and use your numbers. '
            'You can check and change everything before it is logged.',
            style: theme.textTheme.bodySmall,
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
        ],
      ),
    );
  }
}
