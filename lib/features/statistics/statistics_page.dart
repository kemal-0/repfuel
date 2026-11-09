import 'package:custom_tracker/app/active_tab.dart';
import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/diary/month_sheet.dart';
import 'package:custom_tracker/features/training/data/measurements_repository.dart';
import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/weight/data/weight_repository.dart';
import 'package:custom_tracker/features/weight/weight_history_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_format.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/models/weight_entry.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:custom_tracker/shared/widgets/macro_split.dart';
import 'package:custom_tracker/shared/widgets/progress_chart.dart';
import 'package:custom_tracker/shared/widgets/search_picker.dart';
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
  int _goalStreak = 0;
  int _bestGoalStreak = 0;
  int _logStreak = 0;

  List<MeasurementType> _types = const [];
  int? _typeId;
  List<ProgressPoint> _typeSeries = const [];

  List<ExerciseDef> _exercises = const [];
  int? _exerciseId;
  List<ProgressPoint> _liftSeries = const [];
  bool _volumeOn = true;
  DateTime _volumeDay = dayStart(DateTime.now());
  Map<ExerciseKind, double> _dayVolume = const {};
  Map<ExerciseKind, double> _averageVolume = const {};

  ExerciseDef? get _selectedExercise =>
      _exercises.where((item) => item.id == _exerciseId).firstOrNull;

  Future<void> _pickExercise() async {
    final pick = await showSearchPicker<ExerciseDef>(
      context: context,
      title: 'Exercise',
      items: _exercises,
      label: (def) => def.name,
      subtitle: (def) => def.kind.label,
    );
    if (pick?.item == null) return;
    setState(() => _exerciseId = pick!.item!.id);
    await _load();
  }

  bool _loading = true;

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
    final results = await _diary.goalResults(DateTime(2020), to);
    final loggedDays = (await _diary.totalsByDay(DateTime(2020), to)).keys.toSet();
    final hitDays = {
      for (final entry in results.entries)
        if (entry.value == GoalResult.hit) entry.key,
    };

    final types = await _measurements.types();
    final typeId = types.any((type) => type.id == _typeId)
        ? _typeId
        : (types.isEmpty ? null : types.first.id);
    final typeSeries = typeId == null
        ? <ProgressPoint>[]
        : (await _measurements.history(typeId, from: from))
              .map((point) => ProgressPoint(point.day, Units.fromCm(point.cm)))
              .toList();

    final exercises = await _training.catalog();
    final exercise =
        exercises.where((item) => item.id == _exerciseId).firstOrNull ??
        exercises.firstOrNull;
    final liftSeries = <ProgressPoint>[
      if (exercise != null)
        for (final session in await _training.sessions(exercise.id, from: from))
          if (session.top(exercise.kind) != null)
            ProgressPoint(
              session.day,
              exercise.kind.display(session.top(exercise.kind)!),
            ),
    ];
    final volumeOn = await _settings.volumeTracking();
    final dayVolume = volumeOn
        ? await _training.volumeOn(_volumeDay)
        : const <ExerciseKind, double>{};
    final averageVolume = volumeOn
        ? await _training.averageDailyVolume()
        : const <ExerciseKind, double>{};

    if (!mounted) return;
    setState(() {
      _entries = entries;
      _trend = _movingAverage(entries, 7);
      _totals = totals;
      _daysLogged = daysLogged;
      _goalStreak = currentStreak(hitDays, to);
      _bestGoalStreak = bestStreak(hitDays);
      _logStreak = currentStreak(loggedDays, to);
      _goalWeight = goal;
      _types = types;
      _typeId = typeId;
      _typeSeries = typeSeries;
      _exercises = exercises;
      _exerciseId = exercise?.id;
      _liftSeries = liftSeries;
      _volumeOn = volumeOn;
      _dayVolume = dayVolume;
      _averageVolume = averageVolume;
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

  Future<void> _logWeight() async {
    final latest = await _weights.latest();
    if (!mounted) return;
    final controller = TextEditingController(
      text: latest == null ? '' : Units.fromKg(latest.kg).toStringAsFixed(1),
    );
    final kg = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Today's weight"),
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
    if (kg == null) return;
    await _weights.log(WeightEntry(kg: kg, loggedAt: DateTime.now()));
    await _load();
  }

  Future<void> _openWeightHistory() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const WeightHistoryPage()),
    );
    await _load();
  }

  Future<void> _pickVolumeDay() async {
    final picked = await showMonthSheet(context: context, selected: _volumeDay);
    if (picked == null) return;
    setState(() => _volumeDay = dayStart(picked));
    await _load();
  }

  List<Widget> _buildVolume(ThemeData theme) {
    final isToday = _volumeDay == dayStart(DateTime.now());
    final kinds = ExerciseKind.values.where(
      (kind) =>
          _dayVolume.containsKey(kind) || _averageVolume.containsKey(kind),
    );
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    Widget row(String label, String day, String average, TextStyle? style) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(flex: 3, child: Text(label, style: style)),
              Expanded(
                flex: 3,
                child: Text(day, textAlign: TextAlign.end, style: style),
              ),
              Expanded(
                flex: 3,
                child: Text(average, textAlign: TextAlign.end, style: style),
              ),
            ],
          ),
        );

    return [
      Row(
        children: [
          Text('Volume', style: theme.textTheme.titleMedium),
          const Spacer(),
          TextButton.icon(
            onPressed: _pickVolumeDay,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.calendar_today_outlined, size: 16),
            label: Text(isToday ? 'Today' : formatDay(_volumeDay)),
          ),
        ],
      ),
      if (kinds.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('No training logged yet'),
        )
      else ...[
        row('', isToday ? 'Today' : 'That day', 'Daily avg', muted),
        for (final kind in kinds)
          row(
            kind.label,
            _dayVolume[kind] == null
                ? '—'
                : formatVolume(kind, _dayVolume[kind]!),
            _averageVolume[kind] == null
                ? '—'
                : formatVolume(kind, _averageVolume[kind]!),
            theme.textTheme.bodyMedium,
          ),
        Text('Average covers the days you trained', style: muted),
      ],
      const Divider(height: 32),
    ];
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
                if (_volumeOn) ..._buildVolume(theme),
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Weight', style: theme.textTheme.titleMedium),
                    TextButton(
                      onPressed: _openWeightHistory,
                      child: const Text('History'),
                    ),
                  ],
                ),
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
                                '${Units.fromKg(weekly).toStringAsFixed(2)}',
                      unit: weekly == null ? '' : Units.weight.label,
                    ),
                    _Tile(
                      label: 'Days logged',
                      value: '$_daysLogged',
                      unit: _range.days == null ? '' : 'of ${_range.days}',
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _Tile(
                      label: 'Goal streak',
                      value: '$_goalStreak',
                      unit: 'days',
                    ),
                    _Tile(
                      label: 'Best goal streak',
                      value: '$_bestGoalStreak',
                      unit: 'days',
                    ),
                    _Tile(
                      label: 'Logging streak',
                      value: '$_logStreak',
                      unit: 'days',
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text('Macros', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                MacroSplit(totals: _totals),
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
                    unit: Units.length.label,
                    emptyLabel: 'No measurements in this range',
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Text('Exercises', style: theme.textTheme.titleMedium),
                    const SizedBox(width: 16),
                    if (_selectedExercise != null)
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _pickExercise,
                            iconAlignment: IconAlignment.end,
                            icon: const Icon(Icons.search, size: 18),
                            label: Text(
                              _selectedExercise!.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 180,
                  child: ProgressChart(
                    points: _liftSeries,
                    unit: _selectedExercise?.kind.chartUnit ?? Units.weight.label,
                    stepped: _selectedExercise?.kind.usesWeight ?? true,
                    extendToToday: _selectedExercise?.kind.usesWeight ?? true,
                    emptyLabel: _exercises.isEmpty
                        ? 'Add exercises on the Training tab'
                        : 'Nothing logged in this range',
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
