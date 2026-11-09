import 'dart:async';

import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/features/diary/meal_sheet.dart';
import 'package:custom_tracker/shared/day_format.dart';
import 'package:custom_tracker/shared/widgets/food_thumb.dart';
import 'package:custom_tracker/features/diary/month_sheet.dart';
import 'package:custom_tracker/features/photo_meal/data/meal_ai.dart';
import 'package:custom_tracker/features/diary/meal_photo_strip.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/home_widgets.dart';
import 'package:custom_tracker/shared/meal_name.dart';
import 'package:custom_tracker/shared/widgets/calorie_bar_chart.dart';
import 'package:flutter/material.dart';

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
  int _target = 2000;
  int _proteinTarget = 0;
  GoalMode _mode = GoalMode.maintain;
  int _tolerance = 5;
  Map<String, double> _micros = const {};
  Map<String, DayGoal> _weekGoals = const {};
  Map<String, List<MealPhoto>> _photos = const {};
  bool _rating = false;
  bool _loading = true;
  bool _unlocked = false;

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
    final stamped = (await _repository.goalsBetween(_date, _date))[dayKey(_date)];
    final target = stamped?.calories ?? await _settings.calorieTarget();
    final proteinTarget = stamped?.protein ?? await _settings.proteinTarget();
    final mode = stamped?.mode ?? await _settings.goalMode();
    final tolerance = stamped?.tolerance ?? await _settings.goalTolerance();
    final meals = await _repository.mealsForDay(_date);
    final totals = await _repository.totalsForDay(_date);
    final micros = await _repository.microsForDay(_date);
    final photos = await _repository.photosForDay(_date);
    final weekGoals = await _repository.goalsBetween(
      _date.subtract(const Duration(days: 6)),
      _date,
    );
    final week = await _repository.caloriesByDay(
      _date.subtract(const Duration(days: 6)),
      _date,
    );
    unawaited(HomeWidgets.sync());
    if (!mounted) return;
    setState(() {
      _target = target;
      _proteinTarget = proteinTarget;
      _mode = mode;
      _tolerance = tolerance;
      _meals = meals;
      _totals = totals;
      _week = week;
      _micros = micros;
      _photos = photos;
      _weekGoals = weekGoals;
      _loading = false;
    });
  }

  bool get _isToday => dayStart(_date) == dayStart(DateTime.now());

  bool get _isEditable {
    final yesterday = dayStart(
      DateTime.now().subtract(const Duration(days: 1)),
    );
    return _unlocked || !dayStart(_date).isBefore(yesterday);
  }

  void _shiftDay(int days) {
    setState(() {
      _date = _date.add(Duration(days: days));
      _unlocked = false;
    });
    _load();
  }

  Future<void> _pickDate() async {
    final picked = await showMonthSheet(context: context, selected: _date);
    if (picked == null) return;
    setState(() {
      _date = dayStart(picked);
      _unlocked = false;
    });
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
    final today = await _repository.mealNamesForDay(_date);
    final recent = await _repository.recentMealNames();
    if (!mounted) return;

    bool isToday(String name) =>
        today.any((meal) => mealKey(meal) == mealKey(name));

    final suggestions = <String>[
      ...today,
      ...recent.where((name) => !isToday(name)),
    ];

    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('Which meal?'),
            ),
            for (final name in suggestions)
              ListTile(
                leading: Icon(
                  isToday(name)
                      ? Icons.restaurant
                      : Icons.history,
                ),
                title: Text(name),
                onTap: () => Navigator.of(context).pop(name),
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('New meal'),
              onTap: () => Navigator.of(context).pop('0000new'),
            ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;

    final meal = chosen == '0000new' ? await _askMealName() : chosen;
    if (meal == null || !mounted) return;
    await _openMeal(meal);
  }

  Future<String?> _askMealName() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New meal'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Meal name',
            hintText: 'Breakfast, lunch, dinner, snack',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isEmpty) return;
              Navigator.of(context).pop(name);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  String _daySummary() {
    final buffer = StringBuffer()
      ..writeln('Date: ${dayKey(_date)}')
      ..writeln('Calorie target: $_target kcal')
      ..writeln(
        'Consumed: ${_totals.calories.round()} kcal '
        '(protein ${_totals.protein.round()} g, '
        'carbs ${_totals.carbs.round()} g, '
        'fat ${_totals.fat.round()} g)',
      );
    if (_proteinTarget > 0) {
      buffer.writeln('Protein target: $_proteinTarget g');
    }
    buffer.writeln();
    buffer.writeln('Meals:');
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
      final verdict = await const MealAi().rateDay(
        summary: _daySummary(),
      );
      if (!mounted) return;
      setState(() => _rating = false);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('How today looks'),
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
      _toast(e.message);
    }
  }

  Future<void> _copy(List<DiaryItem> items) async {
    final target = await showMonthSheet(context: context, selected: _date);
    if (target == null) return;
    final ids = await _repository.copyItems(items, target);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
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
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Micronutrients',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'AI estimates, only for foods that have them',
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

  void _toast(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remaining = _target - _totals.calories;
    final proteinLeft = _proteinTarget - _totals.protein;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tracking'),
        centerTitle: true,
        backgroundColor: theme.colorScheme.surface,
        actions: [
          if (_meals.isNotEmpty)
            IconButton(
              onPressed: () =>
                  _copy([for (final meal in _meals) ...meal.items]),
              icon: const Icon(Icons.copy_all_outlined),
              tooltip: 'Copy day',
            ),
          IconButton(
            onPressed: _rating ? AiClient.cancel : _rateDay,
            icon: _rating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome_outlined),
            tooltip: _rating ? 'Cancel' : 'Rate my day',
          ),
        ],
      ),
      floatingActionButton: _isEditable
          ? FloatingActionButton(
              onPressed: _chooseMeal,
              child: const Icon(Icons.add),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                _DateBar(
                  date: _date,
                  isToday: _isToday,
                  onPrevious: () => _shiftDay(-1),
                  onNext: _isToday ? null : () => _shiftDay(1),
                  onPick: _pickDate,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_totals.calories.round()} / $_target kcal',
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        remaining >= 0
                            ? '${remaining.round()} kcal left'
                            : '${remaining.abs().round()} kcal over',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color:
                              _mode != GoalMode.bulk &&
                                  -remaining > _target * _tolerance / 100
                              ? theme.colorScheme.error
                              : theme.colorScheme.primary,
                        ),
                      ),
                      if (_proteinTarget > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          proteinLeft > 0
                              ? '${proteinLeft.round()} g protein left'
                              : 'Protein target hit',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: proteinLeft > 0
                                ? theme.colorScheme.onSurfaceVariant
                                : theme.colorScheme.primary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      _MacroRow(totals: _totals),
                      if (_micros.isNotEmpty)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: _showMicros,
                          child: const Text('Micronutrients'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 180,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: CalorieBarChart(
                      endDate: _date,
                      caloriesByDay: _week,
                      target: _target.toDouble(),
                      mode: _mode,
                      tolerance: _tolerance,
                      goals: _weekGoals,
                    ),
                  ),
                ),
                const Divider(height: 32),
                if (!_isEditable)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 16,
                          color: theme.colorScheme.outline,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'This day is locked',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => setState(() => _unlocked = true),
                          child: const Text('Edit this day'),
                        ),
                      ],
                    ),
                  ),
                if (_meals.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('Nothing logged')),
                  )
                else
                  ..._meals.map(
                    (meal) => _MealSection(
                      meal: meal,
                      editable: _isEditable,
                      dayCalories: _totals.calories,
                      photos: _photos[mealKey(meal.name)] ?? const [],
                      onEdit: () => _openMeal(meal.name),
                      onCopy: () => _copy(meal.items),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _MealSection extends StatelessWidget {
  const _MealSection({
    required this.meal,
    required this.editable,
    required this.dayCalories,
    required this.photos,
    required this.onEdit,
    required this.onCopy,
  });

  final MealGroup meal;
  final bool editable;
  final double dayCalories;
  final List<MealPhoto> photos;
  final VoidCallback onEdit;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExpansionTile(
      initiallyExpanded: true,
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text(meal.name, style: theme.textTheme.titleMedium),
      subtitle: Text(
        dayCalories > 0
            ? '${meal.items.length} items  ·  '
                  '${(meal.calories / dayCalories * 100).round()}% of the day'
            : '${meal.items.length} items',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${meal.calories.round()} kcal',
            style: theme.textTheme.titleSmall,
          ),
          IconButton(
            icon: const Icon(Icons.content_copy_outlined, size: 20),
            onPressed: onCopy,
            tooltip: 'Copy',
          ),
          if (editable)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: onEdit,
              tooltip: 'Edit',
            )
          else
            const SizedBox(width: 8),
          const Icon(Icons.expand_more),
        ],
      ),
      children: [
        if (photos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: MealPhotoStrip(photos: photos),
          ),
        for (final item in meal.items)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(left: 16, right: 16),
            leading: FoodThumb.image(
              imagePath: item.imagePath,
              imageUrl: item.imageUrl,
              fallback: Icon(
                item.isText ? Icons.bolt : Icons.fastfood,
                size: 24,
              ),
            ),
            title: Text(item.name),
            subtitle: Text(item.detail),
            trailing: Text('${item.calories.round()} kcal'),
          ),
      ],
    );
  }
}

class _DateBar extends StatelessWidget {
  const _DateBar({
    required this.date,
    required this.isToday,
    required this.onPrevious,
    required this.onNext,
    required this.onPick,
  });

  final DateTime date;
  final bool isToday;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(onPressed: onPrevious, icon: const Icon(Icons.chevron_left)),
        TextButton(
          onPressed: onPick,
          child: Text(isToday ? 'Today' : formatDay(date)),
        ),
        IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right)),
      ],
    );
  }
}

class _MacroRow extends StatelessWidget {
  const _MacroRow({required this.totals});

  final DayTotals totals;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Row(
      children: [
        Text('P ${totals.protein.round()} g', style: style),
        const SizedBox(width: 16),
        Text('C ${totals.carbs.round()} g', style: style),
        const SizedBox(width: 16),
        Text('F ${totals.fat.round()} g', style: style),
      ],
    );
  }
}
