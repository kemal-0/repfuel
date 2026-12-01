import 'dart:async';

import 'package:custom_tracker/app/brand.dart';
import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/diary/diary_item_tile.dart';
import 'package:custom_tracker/features/diary/meal_sheet.dart';
import 'package:custom_tracker/features/diary/month_sheet.dart';
import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_format.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/home_widgets.dart';
import 'package:custom_tracker/shared/meal_name.dart';
import 'package:custom_tracker/shared/widgets/calorie_bar_chart.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool isEditableDay(DateTime day, {DateTime? now}) {
  final today = dayStart(now ?? DateTime.now());
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  return !dayStart(day).isBefore(yesterday);
}

class DiaryPage extends StatefulWidget {
  const DiaryPage({super.key});

  @override
  State<DiaryPage> createState() => _DiaryPageState();
}

class _DiaryPageState extends State<DiaryPage> {
  static final _repository = DiaryRepository(AppDatabase.instance);
  static final _settings = SettingsStore.instance;

  DateTime _date = dayStart(DateTime.now());
  List<MealGroup> _meals = const [];
  DayTotals _totals = DayTotals.empty;
  Map<String, double> _week = const {};
  DayGoal _goal = const DayGoal(
    calories: 2000,
    protein: 0,
    mode: GoalMode.maintain,
    tolerance: 5,
  );
  Map<String, double> _micros = const {};
  Map<String, DayGoal> _weekGoals = const {};
  bool _rating = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _settings.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _settings.revision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final goal = await _repository.goalFor(_date);
    final meals = await _repository.mealsForDay(_date);
    final totals = await _repository.totalsForDay(_date);
    final micros = await _repository.microsForDay(_date);
    final from = _date.subtract(const Duration(days: 6));
    final weekGoals = await _repository.goalsBetween(from, _date);
    final week = await _repository.caloriesByDay(from, _date);
    unawaited(HomeWidgets.sync());
    if (!mounted) return;
    setState(() {
      _goal = goal;
      _meals = meals;
      _totals = totals;
      _week = week;
      _micros = micros;
      _weekGoals = weekGoals;
      _loading = false;
    });
    _maybeCelebrate();
  }

  Future<void> _maybeCelebrate() async {
    if (!_isToday) return;
    final prefs = await SharedPreferences.getInstance();
    final today = dayKey(_date);
    final (low, high) = goalRange(_goal);
    final onTarget = _totals.calories >= low && _totals.calories <= high;
    final protein = _goal.protein > 0 && _totals.protein >= _goal.protein;
    String? message;
    if (protein && prefs.getString('celebrated_protein') != today) {
      await prefs.setString('celebrated_protein', today);
      message = 'Protein goal reached 💪';
    } else if (onTarget && prefs.getString('celebrated_calories') != today) {
      await prefs.setString('celebrated_calories', today);
      message = 'Right on target 🎯';
    }
    if (message != null && mounted) showCelebration(context, message: message);
  }

  bool get _isToday => dayStart(_date) == dayStart(DateTime.now());
  bool get _isEditable => isEditableDay(_date);

  void _shiftDay(int days) {
    setState(() => _date = _date.add(Duration(days: days)));
    _load();
  }

  Future<void> _pickDate() async {
    final picked = await showMonthSheet(context: context, selected: _date);
    if (picked == null) return;
    setState(() => _date = dayStart(picked));
    await _load();
  }

  Future<void> _openMeal(String meal) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MealSheet(date: _date, meal: displayMealName(meal)),
      ),
    );
    if (!mounted) return;
    await _load();
  }

  Future<void> _chooseMeal() async {
    final configured = await _settings.mealNames();
    final logged = await _repository.mealNamesForDay(_date);
    if (!mounted) return;
    bool isLogged(String name) =>
        logged.any((meal) => mealKey(meal) == mealKey(name));
    final names = uniqueMealNames([...configured, ...logged]);

    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Which meal?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final name in names)
                    ActionChip(
                      avatar: isLogged(name)
                          ? const Icon(Icons.check_circle, size: 18)
                          : null,
                      label: Text(name),
                      onPressed: () => Navigator.of(context).pop(name),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: const Text('Other'),
                    onPressed: () => Navigator.of(context).pop('\u0000new'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final meal = chosen == '\u0000new' ? await _askMealName() : chosen;
    if (meal == null || !mounted) return;
    await _openMeal(meal);
  }

  Future<String?> _askMealName() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Meal name'),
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

  Future<void> _adjustGoal() async {
    final calories = TextEditingController(text: '${_goal.calories}');
    final protein = TextEditingController(
      text: _goal.protein > 0 ? '${_goal.protein}' : '',
    );
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Target for ${_isToday ? 'today' : formatDay(_date)}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Only this day changes. Use it for a race day or a lighter day.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: calories,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Calories',
                suffixText: 'kcal',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: protein,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Protein (optional)',
                suffixText: 'g',
              ),
            ),
          ],
        ),
        actions: [
          if (_goal.custom)
            TextButton(
              onPressed: () => Navigator.of(context).pop('reset'),
              child: const Text('Use default'),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == 'reset') {
      await _repository.clearDayGoal(_date);
    } else if (result == 'save') {
      final kcal = int.tryParse(calories.text.trim());
      if (kcal == null || kcal < 500 || kcal > 10000) {
        _toast('Enter a target between 500 and 10000 kcal.');
        return;
      }
      await _repository.setDayGoal(
        _date,
        calories: kcal,
        protein: int.tryParse(protein.text.trim()) ?? 0,
      );
    } else {
      return;
    }
    await _load();
  }

  String _daySummary() {
    final buffer = StringBuffer()
      ..writeln('Date: ${dayKey(_date)}')
      ..writeln('Calorie target: ${_goal.calories} kcal')
      ..writeln(
        'Consumed: ${_totals.calories.round()} kcal '
        '(protein ${_totals.protein.round()} g, '
        'carbs ${_totals.carbs.round()} g, '
        'fat ${_totals.fat.round()} g)',
      );
    if (_goal.protein > 0) buffer.writeln('Protein target: ${_goal.protein} g');
    buffer
      ..writeln()
      ..writeln('Meals:');
    for (final meal in _meals) {
      final items = meal.items
          .map((item) => '${item.name} ${item.grams.round()} g')
          .join('; ');
      buffer.writeln('- ${meal.name} (${meal.calories.round()} kcal): $items');
    }
    return buffer.toString();
  }

  Future<void> _rateDay() async {
    if (_meals.isEmpty) {
      _toast('Nothing logged to rate yet.');
      return;
    }
    setState(() => _rating = true);
    try {
      final verdict = await const FoodAi().rateDay(summary: _daySummary());
      if (!mounted) return;
      setState(() => _rating = false);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(_isToday ? 'How today looks' : 'How this day looked'),
          content: SingleChildScrollView(child: Text(verdict)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() => _rating = false);
      if (e is! AiCancelled) _toast(e.message);
    }
  }

  Future<void> _copy(List<DiaryItem> items, String what) async {
    final today = dayStart(DateTime.now());
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final targets = [
      if (_date != today) (today, 'Today'),
      if (_date != yesterday) (yesterday, 'Yesterday'),
    ];
    final target = await showModalBottomSheet<DateTime>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Copy $what to',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            for (final (day, label) in targets)
              ListTile(
                leading: const Icon(Icons.event_available),
                title: Text(label),
                subtitle: Text(formatDay(day)),
                onTap: () => Navigator.of(context).pop(day),
              ),
          ],
        ),
      ),
    );
    if (target == null) return;
    final ids = await _repository.copyItems(items, target);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('Copied to ${formatDay(target)}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await _repository.removeAll(ids);
              await _load();
            },
          ),
        ),
      );
  }

  void _showMicros() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: [
          Text('Micronutrients', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Stored on each food in your database (filled by AI, editable on '
            'the food). Foods without them are not counted.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final key in microKeys)
            if (_micros[key] != null)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(microLabels[key]!.$1),
                trailing: Text(
                  '${microLabels[key]!.$2 == 'g' ? _micros[key]!.toStringAsFixed(1) : _micros[key]!.round()} '
                  '${microLabels[key]!.$2}',
                ),
              ),
        ],
      ),
    );
  }

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(
          children: [
            IconButton(
              onPressed: () => _shiftDay(-1),
              icon: const Icon(Icons.chevron_left),
              tooltip: 'Previous day',
            ),
            Flexible(
              child: Text(
                _isToday ? 'Today' : formatDay(_date),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              onPressed: _isToday ? null : () => _shiftDay(1),
              icon: const Icon(Icons.chevron_right),
              tooltip: 'Next day',
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_month_outlined),
            tooltip: 'Calendar',
          ),
          IconButton(
            onPressed: _rating ? AiClient.cancel : _rateDay,
            icon: _rating
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome_outlined),
            tooltip: _rating ? 'Cancel' : 'Rate my day',
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'copy') {
                _copy([for (final meal in _meals) ...meal.items], 'this day');
              }
              if (value == 'goal') _adjustGoal();
              if (value == 'micros') _showMicros();
            },
            itemBuilder: (_) => [
              if (_isEditable)
                const PopupMenuItem(
                  value: 'goal',
                  child: Text('Adjust target'),
                ),
              PopupMenuItem(
                value: 'copy',
                enabled: _meals.isNotEmpty,
                child: const Text('Copy day'),
              ),
              PopupMenuItem(
                value: 'micros',
                enabled: _micros.isNotEmpty,
                child: const Text('Micronutrients'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: _isEditable
          ? FloatingActionButton.extended(
              onPressed: _chooseMeal,
              icon: const Icon(Icons.add),
              label: const Text('Log food'),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 104),
                children: [
                  _Hero(
                    totals: _totals,
                    goal: _goal,
                    editable: _isEditable,
                    onAdjust: _adjustGoal,
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 16, 12, 8),
                      child: SizedBox(
                        height: 170,
                        child: CalorieBarChart(
                          endDate: _date,
                          caloriesByDay: _week,
                          target: _goal.calories.toDouble(),
                          mode: _goal.mode,
                          tolerance: _goal.tolerance,
                          goals: _weekGoals,
                        ),
                      ),
                    ),
                  ),
                  if (!_isEditable)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Row(
                        children: [
                          Icon(
                            Icons.visibility_outlined,
                            size: 16,
                            color: theme.colorScheme.outline,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'View only. Days before yesterday are closed.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.outline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (_meals.isEmpty)
                    _Empty(editable: _isEditable)
                  else
                    for (final meal in _meals)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _MealCard(
                          meal: meal,
                          editable: _isEditable,
                          dayCalories: _totals.calories,
                          onEdit: () => _openMeal(meal.name),
                          onCopy: () => _copy(meal.items, meal.name),
                        ),
                      ),
                ],
              ),
            ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.totals,
    required this.goal,
    required this.editable,
    required this.onAdjust,
  });

  final DayTotals totals;
  final DayGoal goal;
  final bool editable;
  final VoidCallback onAdjust;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = Brand.of(context);
    final remaining = goal.calories - totals.calories;
    final (_, high) = goalRange(goal);
    final over = totals.calories > high && goal.mode != GoalMode.bulk;
    final white = theme.textTheme.bodyMedium?.copyWith(color: Colors.white);

    return GradientCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProgressRing(
                value: goal.calories <= 0 ? 0 : totals.calories / goal.calories,
                size: 128,
                stroke: 13,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CountUp(
                      value: remaining.abs().round(),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      remaining >= 0 ? 'kcal left' : 'kcal over',
                      style: white?.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CountUp(
                      value: totals.calories.round(),
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('of ${goal.calories} kcal', style: white),
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: editable ? onAdjust : null,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          [
                            if (over) 'Over target' else goal.mode.label,
                            if (goal.custom) 'custom',
                          ].join(' · '),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: MacroBar(
                  label: 'Protein',
                  grams: totals.protein,
                  target: goal.protein > 0 ? goal.protein : null,
                  color: Colors.white,
                  onDark: true,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: MacroBar(
                  label: 'Carbs',
                  grams: totals.carbs,
                  color: brand.carbs,
                  onDark: true,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: MacroBar(
                  label: 'Fat',
                  grams: totals.fat,
                  color: brand.fat,
                  onDark: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.editable});

  final bool editable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          const Text('🥗', style: TextStyle(fontSize: 56)),
          const SizedBox(height: 12),
          Text('Nothing logged', style: theme.textTheme.titleMedium),
          if (editable) ...[
            const SizedBox(height: 4),
            Text(
              'Tap Log food to start the day.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _MealCard extends StatelessWidget {
  const _MealCard({
    required this.meal,
    required this.editable,
    required this.dayCalories,
    required this.onEdit,
    required this.onCopy,
  });

  final MealGroup meal;
  final bool editable;
  final double dayCalories;
  final VoidCallback onEdit;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final share = dayCalories > 0 ? meal.calories / dayCalories : 0.0;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: editable ? onEdit : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(meal.name, style: theme.textTheme.titleMedium),
                        Text(
                          '${meal.items.length} '
                          '${meal.items.length == 1 ? 'item' : 'items'} · '
                          '${(share * 100).round()}% of the day',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${meal.calories.round()} kcal',
                    style: theme.textTheme.titleMedium,
                  ),
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'copy') onCopy();
                    },
                    itemBuilder: (_) => [
                      if (editable)
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('Edit meal'),
                        ),
                      const PopupMenuItem(
                        value: 'copy',
                        child: Text('Copy to…'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: share.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: theme.colorScheme.primary.withValues(
                  alpha: 0.1,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          for (final item in meal.items)
            DiaryItemTile(item: item, onTap: editable ? onEdit : null),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}
