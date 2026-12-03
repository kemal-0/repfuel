import 'package:custom_tracker/app/brand.dart';
import 'package:custom_tracker/app/shell.dart';
import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/food_library/food_library_page.dart';
import 'package:custom_tracker/features/setup/energy.dart';
import 'package:custom_tracker/features/weight/data/weight_repository.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/ai/ai_provider.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/models/weight_entry.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:custom_tracker/shared/widgets/calorie_range_slider.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:custom_tracker/shared/widgets/secret_controller.dart';
import 'package:custom_tracker/shared/widgets/weight_picker.dart';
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
  static const _steps = 5;
  static const _bodyStep = 1;
  static const _goalsStep = 2;

  var _importedFoods = 0;

  final _age = TextEditingController();
  final _height = TextEditingController();
  final _weightField = TextEditingController();
  final _target = TextEditingController(text: '2000');
  final _protein = TextEditingController();
  final _tolerance = TextEditingController(text: '5');
  final _key = SecretController();

  int _step = 0;
  bool _attempted = false;
  bool _saving = false;
  bool _keyVisible = false;
  bool _checkingKey = false;
  String? _keyError;
  bool _targetEdited = false;
  Sex _sex = Sex.male;
  ActivityLevel _activity = ActivityLevel.moderate;
  GoalMode _mode = GoalMode.maintain;
  int _below = defaultGoalMargin;
  int _above = defaultGoalMargin;
  WeightUnit _weight = WeightUnit.kg;
  LengthUnit _length = LengthUnit.cm;
  AiProvider _provider = AiProvider.claude;

  @override
  void dispose() {
    for (final controller in [
      _age,
      _height,
      _weightField,
      _target,
      _protein,
      _tolerance,
      _key,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  double? _number(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.'));

  double? get _kg {
    final value = _number(_weightField);
    if (value == null) return null;
    final kg = value * _weight.kilograms;
    return kg >= 25 && kg <= 400 ? kg : null;
  }

  double? get _cm {
    final value = _number(_height);
    if (value == null) return null;
    final cm = value * _length.centimetres;
    return cm >= 100 && cm <= 250 ? cm : null;
  }

  int? get _years {
    final value = int.tryParse(_age.text.trim());
    return value != null && value >= 13 && value <= 100 ? value : null;
  }

  double? get _bmr {
    final kg = _kg;
    final cm = _cm;
    final age = _years;
    if (kg == null || cm == null || age == null) return null;
    return mifflinStJeor(sex: _sex, kg: kg, cm: cm, age: age);
  }

  bool get _bodyEmpty =>
      _age.text.trim().isEmpty &&
      _height.text.trim().isEmpty &&
      _weightField.text.trim().isEmpty;

  bool get _bodyValid => _bodyEmpty || _bmr != null;

  bool get _goalsValid =>
      validateCalorieTarget(_target.text) == null &&
      validateProteinTarget(_protein.text) == null &&
      (_mode == GoalMode.custom || validateTolerance(_tolerance.text) == null);

  void _applySuggestion() {
    final bmr = _bmr;
    if (bmr == null || _targetEdited) return;
    _target.text = suggestedCalories(
      bmr: bmr,
      activity: _activity,
      mode: _mode,
    ).toString();
    _protein.text = suggestedProtein(kg: _kg!, mode: _mode).toString();
  }

  void _next() {
    if (_step == _bodyStep && !_bodyValid) {
      setState(() => _attempted = true);
      return;
    }
    if (_step == _goalsStep && !_goalsValid) {
      setState(() => _attempted = true);
      return;
    }
    if (_step == _steps - 1) {
      _finish(withKey: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _attempted = false;
      if (_step == _bodyStep) _applySuggestion();
      _step++;
    });
  }

  Future<void> _toggleKey() async {
    if (!_keyVisible && !await confirmOwner(context)) return;
    if (!mounted) return;
    setState(() {
      _keyVisible = !_keyVisible;
      _key.revealed = _keyVisible;
    });
  }

  void _back() {
    FocusScope.of(context).unfocus();
    setState(() => _step--);
  }

  Future<void> _finish({required bool withKey}) async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final key = _key.text.trim();
    if (withKey && key.isNotEmpty) {
      setState(() {
        _checkingKey = true;
        _keyError = null;
      });
      final problem = AiKeys.problem(
        await AiKeys.check(_provider, key),
        _provider,
      );
      if (!mounted) return;
      setState(() => _checkingKey = false);
      if (problem != null) {
        setState(() {
          _saving = false;
          _keyError = problem;
        });
        return;
      }
    }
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
    if (_mode == GoalMode.custom) {
      await _settings.setGoalRange(_below, _above);
    } else {
      await _settings.setGoalTolerance(int.parse(_tolerance.text.trim()));
    }
    await _settings.setWeightUnit(_weight);
    await _settings.setLengthUnit(_length);
    final kg = _kg;
    if (kg != null) {
      await WeightRepository(AppDatabase.instance)
          .log(WeightEntry(kg: kg, loggedAt: DateTime.now()));
    }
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
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GradientCard(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('🥑 🏋️ 📈', style: TextStyle(fontSize: 40)),
            const SizedBox(height: 20),
            Text(
              "Let's get you\nset up",
              style: theme.textTheme.displaySmall?.copyWith(
                color: Colors.white,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Two minutes, and your targets are tuned to you.',
              style: theme.textTheme.titleMedium?.copyWith(
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      const _Feature(
        '📸',
        'Snap your plate',
        'AI names every food and estimates it.',
      ),
      const _Feature('🥣', 'Presets', 'Your usual oat bowl in one tap.'),
      const _Feature(
        '🏋️',
        'Live workouts',
        'Rest timer, last numbers, full summary.',
      ),
      const _Feature('🔒', 'Yours only', 'Everything stays on this phone.'),
    ],
  );

  Widget _body(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('About you', style: theme.textTheme.headlineMedium),
      const SizedBox(height: 6),
      Text(
        'Used to work out how much energy you burn. Leave empty to set '
        'targets by hand.',
        style: theme.textTheme.bodyMedium,
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(
            child: SegmentedButton<WeightUnit>(
              segments: [
                for (final unit in WeightUnit.values)
                  ButtonSegment(value: unit, label: Text(unit.label)),
              ],
              selected: {_weight},
              showSelectedIcon: false,
              onSelectionChanged: (selection) =>
                  setState(() => _weight = selection.first),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SegmentedButton<LengthUnit>(
              segments: [
                for (final unit in LengthUnit.values)
                  ButtonSegment(value: unit, label: Text(unit.label)),
              ],
              selected: {_length},
              showSelectedIcon: false,
              onSelectionChanged: (selection) =>
                  setState(() => _length = selection.first),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          for (final (sex, label, emoji) in const [
            (Sex.male, 'Male', '👨'),
            (Sex.female, 'Female', '👩'),
          ]) ...[
            if (sex == Sex.female) const SizedBox(width: 12),
            Expanded(
              child: _ChoiceCard(
                emoji: emoji,
                label: label,
                selected: _sex == sex,
                onTap: () => setState(() => _sex = sex),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _age,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Age',
                errorText: _attempted && _years == null && !_bodyEmpty
                    ? '13–100'
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _height,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Height',
                suffixText: _length.label,
                errorText: _attempted && _cm == null && !_bodyEmpty
                    ? 'Check'
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: WeightField(
              controller: _weightField,
              unit: _weight,
              onChanged: () => setState(() {}),
              errorText: _attempted && _kg == null && !_bodyEmpty
                  ? 'Check'
                  : null,
            ),
          ),
        ],
      ),
      const SizedBox(height: 20),
      Text('How active are you?', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      for (final level in ActivityLevel.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _ChoiceCard(
            emoji: level.emoji,
            label: level.label,
            detail: level.detail,
            selected: _activity == level,
            onTap: () => setState(() => _activity = level),
          ),
        ),
    ],
  );

  Widget _goals(ThemeData theme) {
    final bmr = _bmr;
    final brand = Brand.of(context);
    final target = int.tryParse(_target.text.trim());
    final tolerance = int.tryParse(_tolerance.text.trim());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text("What's the goal?", style: theme.textTheme.headlineMedium),
        const SizedBox(height: 16),
        for (final row in const [
          [(GoalMode.cut, '🔥'), (GoalMode.maintain, '⚖️')],
          [(GoalMode.bulk, '💪'), (GoalMode.custom, '🎚️')],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              spacing: 10,
              children: [
                for (final (mode, emoji) in row)
                  Expanded(
                    child: _ChoiceCard(
                      emoji: emoji,
                      label: mode.label,
                      selected: _mode == mode,
                      onTap: () => setState(() {
                        _mode = mode;
                        _applySuggestion();
                      }),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        if (bmr != null)
          GradientCard(
            child: Row(
              children: [
                Expanded(child: _Stat('Resting burn', '${bmr.round()}', 'BMR')),
                Expanded(
                  child: _Stat(
                    'Daily burn',
                    '${(bmr * _activity.factor).round()}',
                    _activity.label,
                  ),
                ),
                Expanded(
                  child: _Stat('Your target', '${target ?? '-'}', _mode.label),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        TextField(
          controller: _target,
          keyboardType: TextInputType.number,
          style: theme.textTheme.titleLarge,
          onChanged: (_) => setState(() => _targetEdited = true),
          decoration: InputDecoration(
            labelText: 'Daily calorie target',
            suffixText: 'kcal',
            helperText: bmr == null
                ? 'Fill in About you for a personal suggestion'
                : 'Suggested from your numbers. Change it if you like.',
            errorText: _attempted ? validateCalorieTarget(_target.text) : null,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _protein,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Protein (optional)',
                  suffixText: 'g',
                  errorText: _attempted
                      ? validateProteinTarget(_protein.text)
                      : null,
                ),
              ),
            ),
            if (_mode != GoalMode.custom) ...[
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _tolerance,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Tolerance',
                    suffixText: '%',
                    errorText: _attempted
                        ? validateTolerance(_tolerance.text)
                        : null,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (_mode == GoalMode.custom && target != null && target >= 500) ...[
          const SizedBox(height: 16),
          CalorieRangeSlider(
            target: target,
            below: _below,
            above: _above,
            onChanged: (below, above) => setState(() {
              _below = below;
              _above = above;
            }),
          ),
        ],
        if (target != null && tolerance != null) ...[
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final (low, high) = goalRange(
                DayGoal(
                  calories: target,
                  protein: 0,
                  mode: _mode,
                  tolerance: tolerance,
                  below: _below,
                  above: _above,
                ),
              );
              return Text(
                '🎯 A day counts as met between ${low.round()} and '
                '${high.round()} kcal.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: brand.success,
                  fontWeight: FontWeight.w600,
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Future<void> _openLibrary() async {
    final added = await Navigator.of(context)
        .push<int>(MaterialPageRoute(builder: (_) => const FoodLibraryPage()));
    if (added != null && mounted) setState(() => _importedFoods += added);
  }

  Widget _foods(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Starter foods', style: theme.textTheme.headlineMedium),
      const SizedBox(height: 4),
      Text('Optional', style: theme.textTheme.labelLarge),
      const SizedBox(height: 12),
      Text(
        'Pick everyday foods and dishes from around the world to start '
        'your food list. Numbers come from USDA FoodData Central where '
        'available. You can import more later from My food database.',
        style: theme.textTheme.bodyMedium,
      ),
      const SizedBox(height: 16),
      FilledButton.tonalIcon(
        onPressed: _openLibrary,
        icon: const Icon(Icons.playlist_add),
        label: const Text('Choose foods'),
      ),
      if (_importedFoods > 0) ...[
        const SizedBox(height: 12),
        Text(
          '$_importedFoods ${_importedFoods == 1 ? 'food' : 'foods'} imported',
          style: theme.textTheme.titleSmall,
        ),
      ],
    ],
  );

  Widget _ai(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Your AI helper', style: theme.textTheme.headlineMedium),
      const SizedBox(height: 4),
      Text('Optional', style: theme.textTheme.labelLarge),
      const SizedBox(height: 12),
      Text(
        'With an API key you can photograph a meal, describe it in words, '
        'or fill a new food in one tap. Requests go straight to the '
        'provider and are billed to your own account.',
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
        onSelectionChanged: (selection) => setState(() {
          _provider = selection.first;
          _keyError = null;
        }),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _key,
        onChanged: (_) {
          if (_keyError != null) setState(() => _keyError = null);
        },
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: '${_provider.label} API key',
          helperText:
              'Get one at ${_provider.keyHost}. '
              'We check it before saving.',
          errorText: _keyError,
          errorMaxLines: 3,
          suffixIcon: IconButton(
            onPressed: _toggleKey,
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
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
              child: Row(
                children: [
                  for (var i = 0; i < _steps; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _step ? 28 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i <= _step
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    'Step ${_step + 1} of $_steps',
                    style: theme.textTheme.labelMedium,
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _saving ? null : _skipAll,
                    child: const Text('Skip setup'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0.06, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: SingleChildScrollView(
                  key: ValueKey(_step),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(20),
                  child: switch (_step) {
                    0 => _welcome(theme),
                    1 => _body(theme),
                    2 => _goals(theme),
                    3 => _foods(theme),
                    _ => _ai(theme),
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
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
                      onPressed: _saving ? null : () => _finish(withKey: false),
                      child: const Text('Skip'),
                    ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving ? null : _next,
                    child: Text(
                      _checkingKey
                          ? 'Checking key…'
                          : last
                          ? 'Finish'
                          : _step == 0
                          ? "Let's go"
                          : 'Next',
                    ),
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

class _Feature extends StatelessWidget {
  const _Feature(this.emoji, this.title, this.detail);

  final String emoji;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          EmojiBadge(emoji, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                Text(detail, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.emoji,
    required this.label,
    required this.selected,
    required this.onTap,
    this.detail,
  });

  final String emoji;
  final String label;
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final content = [
      Text(emoji, style: const TextStyle(fontSize: 26)),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.titleSmall),
            if (detail != null) Text(detail!, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    ];
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: selected
            ? scheme.primary.withValues(alpha: 0.12)
            : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: content),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.caption);

  final String label;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final white = Colors.white.withValues(alpha: 0.85);
    return Column(
      children: [
        Text(label, style: theme.textTheme.labelSmall?.copyWith(color: white)),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          caption,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(color: white),
        ),
      ],
    );
  }
}
