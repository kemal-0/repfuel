import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:flutter/material.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December',
];

const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

Color _resultColor(Brightness brightness, GoalResult result, ColorScheme scheme) =>
    switch (result) {
      GoalResult.hit =>
        brightness == Brightness.dark
            ? const Color(0xFF3FA88A)
            : const Color(0xFF2E9E83),
      GoalResult.near =>
        brightness == Brightness.dark
            ? const Color(0xFFBE7A2C)
            : const Color(0xFFC2701A),
      GoalResult.miss => scheme.error,
    };

Future<DateTime?> showMonthSheet({
  required BuildContext context,
  required DateTime selected,
}) => showModalBottomSheet<DateTime>(
  context: context,
  useSafeArea: true,
  builder: (_) => _MonthSheet(selected: selected),
);

class _MonthSheet extends StatefulWidget {
  const _MonthSheet({required this.selected});

  final DateTime selected;

  @override
  State<_MonthSheet> createState() => _MonthSheetState();
}

class _MonthSheetState extends State<_MonthSheet> {
  static final _repository = DiaryRepository(AppDatabase.instance);
  static final _settings = SettingsStore.instance;

  late DateTime _month = DateTime(widget.selected.year, widget.selected.month);
  Map<String, GoalResult> _results = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final from = _month;
    final to = DateTime(_month.year, _month.month + 1, 0);
    final totals = await _repository.totalsByDay(from, to);
    final goals = await _repository.goalsBetween(from, to);
    final fallback = DayGoal(
      calories: await _settings.calorieTarget(),
      protein: await _settings.proteinTarget(),
      mode: await _settings.goalMode(),
      tolerance: await _settings.goalTolerance(),
    );
    if (!mounted) return;
    setState(() {
      _results = {
        for (final entry in totals.entries)
          entry.key: evaluateGoal(
            goals[entry.key] ?? fallback,
            entry.value.calories,
            entry.value.protein,
          ),
      };
    });
  }

  void _shift(int months) {
    setState(() {
      _month = DateTime(_month.year, _month.month + months);
      _results = const {};
    });
    _load();
  }

  Widget _legend(GoalResult result, String label, ThemeData theme) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _Mark(result: result, color: _resultColor(theme.brightness, result, theme.colorScheme)),
      const SizedBox(width: 4),
      Text(label, style: theme.textTheme.labelSmall),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = dayStart(DateTime.now());
    final atCurrentMonth =
        _month.year == today.year && _month.month == today.month;
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leading = _month.weekday - 1;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => _shift(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${_months[_month.month - 1]} ${_month.year}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                onPressed: atCurrentMonth ? null : () => _shift(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Row(
            children: [
              for (final label in _weekdays)
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < leading; i++) const SizedBox.shrink(),
              for (var day = 1; day <= daysInMonth; day++)
                _DayCell(
                  date: DateTime(_month.year, _month.month, day),
                  result: _results[dayKey(
                    DateTime(_month.year, _month.month, day),
                  )],
                  selected:
                      dayStart(widget.selected) ==
                      DateTime(_month.year, _month.month, day),
                  today: today == DateTime(_month.year, _month.month, day),
                  enabled: !DateTime(
                    _month.year,
                    _month.month,
                    day,
                  ).isAfter(today),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            children: [
              _legend(GoalResult.hit, 'Goal met', theme),
              _legend(GoalResult.near, 'Close', theme),
              _legend(GoalResult.miss, 'Missed', theme),
            ],
          ),
        ],
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({required this.result, required this.color});

  final GoalResult result;
  final Color color;

  @override
  Widget build(BuildContext context) => switch (result) {
    GoalResult.hit => Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
    GoalResult.near => Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 1.5),
      ),
    ),
    GoalResult.miss => Container(width: 8, height: 2, color: color),
  };
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.result,
    required this.selected,
    required this.today,
    required this.enabled,
  });

  final DateTime date;
  final GoalResult? result;
  final bool selected;
  final bool today;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: enabled ? () => Navigator.of(context).pop(date) : null,
      child: Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: selected ? colors.secondaryContainer : null,
          borderRadius: BorderRadius.circular(8),
          border: today ? Border.all(color: colors.outline) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${date.day}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: enabled ? colors.onSurface : colors.outline,
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 8,
              child: result == null
                  ? null
                  : Center(
                      child: _Mark(
                        result: result!,
                        color: _resultColor(theme.brightness, result!, colors),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
