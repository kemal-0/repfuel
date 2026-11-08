import 'package:custom_tracker/app/active_tab.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/photo_meal/data/deepseek_api.dart';
import 'package:custom_tracker/features/training/data/measurements_repository.dart';
import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/weight/data/weight_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/models/weight_entry.dart';
import 'package:custom_tracker/shared/widgets/macro_donut.dart';
import 'package:custom_tracker/shared/widgets/progress_chart.dart';
import 'package:custom_tracker/shared/widgets/weight_chart.dart';
import 'package:flutter/material.dart';

enum StatsRange {
  week(7, '7d'),
  month(30, '30d'),
  quarter(90, '90d'),
  all(null, 'All');

  const StatsRange(this.days, this.label);

  final int? days;
  final String label;
}

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key});

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  static final _weights = WeightRepository(AppDatabase.instance);
  static final _diary = DiaryRepository(AppDatabase.instance);
  static final _settings = SettingsStore.instance;
  static final _measurements = MeasurementsRepository(AppDatabase.instance);
  static final _training = TrainingRepository(AppDatabase.instance);

  StatsRange _range = StatsRange.month;

  List<WeightEntry> _entries = const [];
  List<double> _trend = const [];
  DayTotals _totals = DayTotals.empty;
  double? _goalWeight;
  int _daysLogged = 0;

  List<MeasurementType> _types = const [];
  int? _typeId;
  List<ProgressPoint> _typeSeries = const [];

  List<Exercise> _exercises = const [];
  int? _exerciseId;
  List<ProgressPoint> _liftSeries = const [];

  bool _loading = true;
  bool _analysing = false;

  void _onTabChanged() {
    if (activeTab.value == statisticsTab) _load();
  }

  @override
  void initState() {
    super.initState();
    activeTab.addListener(_onTabChanged);
    _settings.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    activeTab.removeListener(_onTabChanged);
    _settings.revision.removeListener(_load);
    super.dispose();
  }

  DateTime? get _from => _range.days == null
      ? null
      : dayStart(DateTime.now()).subtract(Duration(days: _range.days! - 1));

  Future<void> _load() async {
    final from = _from;
    final to = DateTime.now();
    final entries = await _weights.since(from);
    final totals = await _diary.totalsBetween(
      from ?? DateTime(2020),
      to,
    );
    final daysLogged = await _diary.daysLoggedBetween(
      from ?? DateTime(2020),
      to,
    );
    final goal = await _settings.goalWeight();

    final types = await _measurements.types();
    final typeId = types.any((type) => type.id == _typeId)
        ? _typeId
        : (types.isEmpty ? null : types.first.id);
    final typeSeries = typeId == null
        ? <ProgressPoint>[]
        : (await _measurements.history(typeId, from: from))
              .map((point) => ProgressPoint(point.day, point.cm))
              .toList();

    final exercises = await _training.allExercises();
    final exerciseId = exercises.any((item) => item.id == _exerciseId)
        ? _exerciseId
        : (exercises.isEmpty ? null : exercises.first.id);
    final liftSeries = exerciseId == null
        ? <ProgressPoint>[]
        : (await _training.history(exerciseId, from: from))
              .map((point) => ProgressPoint(point.day, point.kg))
              .toList();

    if (!mounted) return;
    setState(() {
      _entries = entries;
      _trend = _movingAverage(entries, 7);
      _totals = totals;
      _daysLogged = daysLogged;
      _goalWeight = goal;
      _types = types;
      _typeId = typeId;
      _typeSeries = typeSeries;
      _exercises = exercises;
      _exerciseId = exerciseId;
      _liftSeries = liftSeries;
      _loading = false;
    });
  }

  static List<double> _movingAverage(List<WeightEntry> entries, int window) {
    final result = <double>[];
    for (var i = 0; i < entries.length; i++) {
      final start = i - window + 1 < 0 ? 0 : i - window + 1;
      var sum = 0.0;
      for (var j = start; j <= i; j++) {
        sum += entries[j].kg;
      }
      result.add(sum / (i - start + 1));
    }
    return result;
  }

  double? get _weeklyChange {
    if (_trend.length < 2) return null;
    final days = _entries.last.loggedAt
        .difference(_entries.first.loggedAt)
        .inDays;
    if (days <= 0) return null;
    return (_trend.last - _trend.first) / days * 7;
  }

  String? get _projection {
    final goal = _goalWeight;
    final weekly = _weeklyChange;
    if (goal == null || weekly == null || _trend.isEmpty) return null;
    final gap = goal - _trend.last;
    if (gap.abs() < 0.2) return 'Goal reached';
    if (weekly == 0 || gap.sign != weekly.sign) {
      return 'Not trending toward goal';
    }
    final weeks = gap / weekly;
    if (weeks > 260) return 'More than 5 years at this rate';
    final date = DateTime.now().add(Duration(days: (weeks * 7).round()));
    return 'On track for ${dayKey(date)}';
  }

  static String _trim(double value) => value == value.roundToDouble()
      ? value.round().toString()
      : value.toStringAsFixed(1);

  Future<String> _progressSummary() async {
    final from = _from;
    final today = dayStart(DateTime.now());
    final calorieTarget = await _settings.calorieTarget();
    final proteinTarget = await _settings.proteinTarget();

    final buffer = StringBuffer()
      ..writeln('Period: ${_range.label == 'All' ? 'all time' : 'last ${_range.days} days'}');

    if (_daysLogged > 0) {
      buffer.writeln(
        'Calories: ${(_totals.calories / _daysLogged).round()} kcal/day '
        'averaged over $_daysLogged logged days (target $calorieTarget)',
      );
      buffer.writeln(
        'Protein: ${(_totals.protein / _daysLogged).round()} g/day'
        '${proteinTarget > 0 ? ' (target $proteinTarget g)' : ''}',
      );
    } else {
      buffer.writeln('Calories: nothing logged in this period');
    }

    if (_entries.length >= 2) {
      final days = _entries.last.loggedAt
          .difference(_entries.first.loggedAt)
          .inDays;
      final change = _entries.last.kg - _entries.first.kg;
      final weekly = days > 0 ? change / days * 7 : 0.0;
      buffer.writeln(
        'Bodyweight: ${_trim(_entries.first.kg)} -> '
        '${_trim(_entries.last.kg)} kg over $days days '
        '(${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)} kg, '
        '${weekly >= 0 ? '+' : ''}${weekly.toStringAsFixed(2)} kg/week, '
        '${_entries.length} weigh-ins)',
      );
    } else {
      buffer.writeln('Bodyweight: not enough weigh-ins in this period');
    }

    buffer.writeln();
    buffer.writeln('Lifts:');
    final exercises = await _training.allExercises();
    if (exercises.isEmpty) {
      buffer.writeln('- no exercises in the program');
    }
    for (final exercise in exercises) {
      final all = await _training.history(exercise.id);
      if (all.isEmpty) {
        buffer.writeln('- ${exercise.name} ${exercise.scheme}: never logged');
        continue;
      }
      final inRange = from == null
          ? all
          : all.where((point) => !point.day.isBefore(from)).toList();
      final stale = today.difference(dayStart(all.last.day)).inDays;
      if (inRange.length >= 2) {
        final change = inRange.last.kg - inRange.first.kg;
        buffer.writeln(
          '- ${exercise.name} ${exercise.scheme}: '
          '${_trim(inRange.first.kg)} -> ${_trim(inRange.last.kg)} kg '
          '(${change >= 0 ? '+' : ''}${_trim(change)}), '
          'last changed $stale days ago',
        );
      } else {
        buffer.writeln(
          '- ${exercise.name} ${exercise.scheme}: '
          '${_trim(all.last.kg)} kg unchanged for $stale days',
        );
      }
    }

    buffer.writeln();
    buffer.writeln('Measurements:');
    if (_types.isEmpty) buffer.writeln('- none defined');
    for (final type in _types) {
      final points = await _measurements.history(type.id, from: from);
      if (points.length >= 2) {
        final change = points.last.cm - points.first.cm;
        buffer.writeln(
          '- ${type.name}: ${points.first.cm.toStringAsFixed(1)} -> '
          '${points.last.cm.toStringAsFixed(1)} cm '
          '(${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)})',
        );
      } else if (points.length == 1) {
        buffer.writeln(
          '- ${type.name}: single reading '
          '${points.first.cm.toStringAsFixed(1)} cm, no trend yet',
        );
      } else {
        buffer.writeln('- ${type.name}: no data in this period');
      }
    }

    return buffer.toString();
  }

  Future<void> _analyse() async {
    final key = await _settings.apiKey();
    if (!mounted) return;
    if (key == null || key.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add your DeepSeek API key in Profile first.'),
        ),
      );
      return;
    }

    setState(() => _analysing = true);
    try {
      final summary = await _progressSummary();
      final verdict = await const DeepSeekApi().analyseProgress(
        summary: summary,
        apiKey: key,
      );
      if (!mounted) return;
      setState(() => _analysing = false);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Progress · ${_range.label}'),
          content: SingleChildScrollView(child: Text(verdict)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } on DeepSeekException catch (e) {
      if (!mounted) return;
      setState(() => _analysing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _analysing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not reach DeepSeek. Check your connection.'),
        ),
      );
    }
  }

  Future<void> _logWeight() async {
    final latest = await _weights.latest();
    if (!mounted) return;
    final controller = TextEditingController(
      text: latest?.kg.toStringAsFixed(1) ?? '',
    );
    final kg = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Today's weight"),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Weight', suffixText: 'kg'),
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
              if (value == null || value <= 0 || value > 500) return;
              Navigator.of(context).pop(value);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (kg == null) return;
    await _weights.log(WeightEntry(kg: kg, loggedAt: DateTime.now()));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avgDaily = _daysLogged == 0 ? 0.0 : _totals.calories / _daysLogged;
    final weekly = _weeklyChange;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistics'),
        centerTitle: true,
        backgroundColor: theme.colorScheme.surface,
        actions: [
          IconButton(
            onPressed: _analysing ? null : _analyse,
            tooltip: 'Analyse progress',
            icon: _analysing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _logWeight,
        icon: const Icon(Icons.monitor_weight_outlined),
        label: const Text('Log weight'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                SegmentedButton<StatsRange>(
                  segments: [
                    for (final range in StatsRange.values)
                      ButtonSegment(value: range, label: Text(range.label)),
                  ],
                  selected: {_range},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) {
                    setState(() => _range = selection.first);
                    _load();
                  },
                ),
                const SizedBox(height: 24),
                Text('Weight', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                SizedBox(
                  height: 200,
                  child: WeightChart(
                    entries: _entries,
                    trend: _trend,
                    goalWeight: _goalWeight,
                  ),
                ),
                if (_projection != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _projection!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.tertiary,
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                Text('Summary', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _Tile(
                      label: 'Avg daily',
                      value: '${avgDaily.round()}',
                      unit: 'kcal',
                    ),
                    _Tile(
                      label: 'Weight / week',
                      value: weekly == null
                          ? '—'
                          : '${weekly > 0 ? '+' : ''}'
                                '${weekly.toStringAsFixed(2)}',
                      unit: weekly == null ? '' : 'kg',
                    ),
                    _Tile(
                      label: 'Days logged',
                      value: '$_daysLogged',
                      unit: _range.days == null ? '' : 'of ${_range.days}',
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text('Macros', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                SizedBox(height: 200, child: MacroDonut(totals: _totals)),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Text(
                      'Measurements',
                      style: theme.textTheme.titleMedium,
                    ),
                    const Spacer(),
                    if (_types.isNotEmpty)
                      DropdownButton<int>(
                        value: _typeId,
                        underline: const SizedBox.shrink(),
                        items: [
                          for (final type in _types)
                            DropdownMenuItem(
                              value: type.id,
                              child: Text(type.name),
                            ),
                        ],
                        onChanged: (value) {
                          setState(() => _typeId = value);
                          _load();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 180,
                  child: ProgressChart(
                    points: _typeSeries,
                    unit: 'cm',
                    emptyLabel: 'No measurements in this range',
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Text('Lifts', style: theme.textTheme.titleMedium),
                    const Spacer(),
                    if (_exercises.isNotEmpty)
                      Flexible(
                        child: DropdownButton<int>(
                          value: _exerciseId,
                          isExpanded: true,
                          underline: const SizedBox.shrink(),
                          items: [
                            for (final exercise in _exercises)
                              DropdownMenuItem(
                                value: exercise.id,
                                child: Text(
                                  exercise.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            setState(() => _exerciseId = value);
                            _load();
                          },
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 180,
                  child: ProgressChart(
                    points: _liftSeries,
                    unit: 'kg',
                    stepped: true,
                    extendToToday: true,
                    emptyLabel: _exercises.isEmpty
                        ? 'Add exercises on the Training tab'
                        : 'No weight logged in this range',
                  ),
                ),
              ],
            ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, required this.unit});

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Column(
            children: [
              Text(value, style: theme.textTheme.titleLarge),
              if (unit.isNotEmpty)
                Text(unit, style: theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
