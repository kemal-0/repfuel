import 'package:custom_tracker/app/shell.dart';
import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/shared/ai/ai_provider.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/material.dart';

String? validateCalorieTarget(String text) {
  final value = int.tryParse(text.trim());
  if (value == null || value < 500 || value > 20000) {
    return 'Enter a number from 500 to 20000';
  }
  return null;
}

String? validateProteinTarget(String text) {
  if (text.trim().isEmpty) return null;
  final value = int.tryParse(text.trim());
  if (value == null || value < 0 || value > 1000) {
    return 'Enter a number from 0 to 1000';
  }
  return null;
}

String? validateTolerance(String text) {
  final value = int.tryParse(text.trim());
  if (value == null || value < 0 || value > 50) {
    return 'Enter a number from 0 to 50';
  }
  return null;
}

class SetupPage extends StatefulWidget {
  const SetupPage({super.key, this.next});

  final WidgetBuilder? next;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  static final _settings = SettingsStore.instance;
  static const _steps = 4;
  static const _goalsStep = 1;

  final _target = TextEditingController(text: '2000');
  final _protein = TextEditingController();
  final _tolerance = TextEditingController(text: '5');
  final _key = TextEditingController();

  int _step = 0;
  bool _attempted = false;
  bool _saving = false;
  bool _keyVisible = false;
  GoalMode _mode = GoalMode.maintain;
  WeightUnit _weight = WeightUnit.kg;
  LengthUnit _length = LengthUnit.cm;
  AiProvider _provider = AiProvider.claude;

  @override
  void dispose() {
    _target.dispose();
    _protein.dispose();
    _tolerance.dispose();
    _key.dispose();
    super.dispose();
  }

  bool get _goalsValid =>
      validateCalorieTarget(_target.text) == null &&
      validateProteinTarget(_protein.text) == null &&
      validateTolerance(_tolerance.text) == null;

  void _next() {
    if (_step == _goalsStep && !_goalsValid) {
      setState(() => _attempted = true);
      return;
    }
    if (_step == _steps - 1) {
      _finish(withKey: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _step++);
  }

  void _back() {
    FocusScope.of(context).unfocus();
    setState(() => _step--);
  }

  Future<void> _finish({required bool withKey}) async {
    if (_saving) return;
    setState(() => _saving = true);
    if (!_goalsValid) {
      setState(() {
        _saving = false;
        _attempted = true;
        _step = _goalsStep;
      });
      return;
    }
    await _settings.setCalorieTarget(int.parse(_target.text.trim()));
    await _settings.setProteinTarget(int.tryParse(_protein.text.trim()) ?? 0);
    await _settings.setGoalMode(_mode);
    await _settings.setGoalTolerance(int.parse(_tolerance.text.trim()));
    await _settings.setWeightUnit(_weight);
    await _settings.setLengthUnit(_length);
    final key = _key.text.trim();
    if (withKey && key.isNotEmpty) {
      await _settings.setAiProvider(_provider);
      await _settings.setAiKey(_provider, key);
    }
    await DiaryRepository(AppDatabase.instance).refreshGoal(DateTime.now());
    await _leave();
  }

  Future<void> _skipAll() async {
    if (_saving) return;
    setState(() => _saving = true);
    await _leave();
  }

  Future<void> _leave() async {
    await _settings.setSetupDone(true);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: widget.next ?? (_) => const AppShell(showIntro: true),
      ),
    );
  }

  Widget _welcome(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Welcome', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 12),
      Text(
        'Log meals and workouts, and follow your progress. '
        'Everything stays on this phone.',
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: 12),
      Text(
        'A few quick questions set up your targets. '
        'You can change them later in Profile.',
        style: theme.textTheme.bodyMedium,
      ),
    ],
  );

  Widget _goals(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Goals', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 16),
      TextField(
        controller: _target,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Daily calorie target',
          suffixText: 'kcal',
          border: const OutlineInputBorder(),
          errorText: _attempted ? validateCalorieTarget(_target.text) : null,
        ),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _protein,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Daily protein target (optional)',
          suffixText: 'g',
          border: const OutlineInputBorder(),
          errorText: _attempted ? validateProteinTarget(_protein.text) : null,
        ),
      ),
      const SizedBox(height: 16),
      SegmentedButton<GoalMode>(
        segments: [
          for (final mode in GoalMode.values)
            ButtonSegment(value: mode, label: Text(mode.label)),
        ],
        selected: {_mode},
        onSelectionChanged: (selection) =>
            setState(() => _mode = selection.first),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _tolerance,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Calorie tolerance',
          helperText: 'How far from the target still counts as met',
          suffixText: '%',
          border: const OutlineInputBorder(),
          errorText: _attempted ? validateTolerance(_tolerance.text) : null,
        ),
      ),
    ],
  );

  Widget _units(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Units', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 16),
      Text('Weight', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      SegmentedButton<WeightUnit>(
        segments: [
          for (final unit in WeightUnit.values)
            ButtonSegment(value: unit, label: Text(unit.label)),
        ],
        selected: {_weight},
        showSelectedIcon: false,
        onSelectionChanged: (selection) =>
            setState(() => _weight = selection.first),
      ),
      const SizedBox(height: 24),
      Text('Length', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      SegmentedButton<LengthUnit>(
        segments: [
          for (final unit in LengthUnit.values)
            ButtonSegment(value: unit, label: Text(unit.label)),
        ],
        selected: {_length},
        showSelectedIcon: false,
        onSelectionChanged: (selection) =>
            setState(() => _length = selection.first),
      ),
    ],
  );

  Widget _ai(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('AI assistant (optional)', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 12),
      Text(
        'Add an API key to log meals from a description or photo. '
        'Requests go straight to the provider and are billed to your own '
        'account.',
        style: theme.textTheme.bodyMedium,
      ),
      const SizedBox(height: 16),
      SegmentedButton<AiProvider>(
        segments: [
          for (final provider in AiProvider.values)
            ButtonSegment(value: provider, label: Text(provider.label)),
        ],
        selected: {_provider},
        showSelectedIcon: false,
        onSelectionChanged: (selection) =>
            setState(() => _provider = selection.first),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _key,
        obscureText: !_keyVisible,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: '${_provider.label} API key',
          helperText: 'Get one at ${_provider.keyHost}',
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            onPressed: () => setState(() => _keyVisible = !_keyVisible),
            icon: Icon(_keyVisible ? Icons.visibility_off : Icons.visibility),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = _step == _steps - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Text(
                    'Step ${_step + 1} of $_steps',
                    style: theme.textTheme.labelLarge,
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _saving ? null : _skipAll,
                    child: const Text('Skip setup'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(value: (_step + 1) / _steps),
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(16),
                child: switch (_step) {
                  0 => _welcome(theme),
                  1 => _goals(theme),
                  2 => _units(theme),
                  _ => _ai(theme),
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  if (_step > 0)
                    TextButton(
                      onPressed: _saving ? null : _back,
                      child: const Text('Back'),
                    ),
                  const Spacer(),
                  if (last)
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => _finish(withKey: false),
                      child: const Text('Skip'),
                    ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving ? null : _next,
                    child: Text(last ? 'Finish' : 'Next'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
