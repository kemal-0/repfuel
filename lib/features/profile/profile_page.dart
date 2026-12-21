import 'dart:async';

import 'package:custom_tracker/app/coach_marks.dart';
import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/profile/appearance_section.dart';
import 'package:custom_tracker/features/profile/export_page.dart';
import 'package:custom_tracker/features/presets/preset_pages.dart';
import 'package:custom_tracker/features/profile/foods_page.dart';
import 'package:custom_tracker/features/profile/meal_names_page.dart';
import 'package:custom_tracker/features/profile/server_page.dart';
import 'package:custom_tracker/features/profile/updates_section.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/ai/ai_provider.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/backup_service.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/notifications.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:file_picker/file_picker.dart';
import 'package:custom_tracker/shared/widgets/calorie_range_slider.dart';
import 'package:custom_tracker/shared/widgets/image_source_sheet.dart';
import 'package:custom_tracker/shared/widgets/secret_controller.dart';
import 'package:custom_tracker/shared/widgets/weight_picker.dart';
import 'package:flutter/material.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static final _settings = SettingsStore.instance;
  static final _backup = BackupService.instance;
  static const _saveDelay = Duration(milliseconds: 600);

  final _targetController = TextEditingController();
  final _proteinController = TextEditingController();
  final _goalController = TextEditingController();
  final _toleranceController = TextEditingController();
  final _keyController = SecretController();
  final _modelController = TextEditingController();
  final _fastModelController = TextEditingController();
  final _restController = TextEditingController();
  final _unsplashController = SecretController();

  GoalMode _goalMode = GoalMode.maintain;
  int _below = defaultGoalMargin;
  int _above = defaultGoalMargin;
  bool _volumeTracking = true;
  bool _fullScreenAlert = false;
  String? _targetError;
  String? _proteinError;
  String? _toleranceError;
  String? _goalError;
  AiProvider _provider = AiProvider.claude;
  Map<AiProvider, String> _aiKeys = {};
  Map<AiProvider, String> _aiModels = {};
  Map<AiProvider, String> _aiFastModels = {};
  String? _restError;

  bool _loading = true;
  bool _keyVisible = false;
  final _keyStatus = <AiProvider, KeyCheck?>{};
  final _checkingKey = <AiProvider>{};
  bool _busy = false;
  Timer? _goalsTimer;
  Timer? _aiTimer;
  Timer? _unsplashTimer;
  KeyCheck? _unsplashStatus;
  bool _checkingUnsplash = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _goalsTimer?.cancel();
    _aiTimer?.cancel();
    _unsplashTimer?.cancel();
    _targetController.dispose();
    _proteinController.dispose();
    _goalController.dispose();
    _toleranceController.dispose();
    _keyController.dispose();
    _modelController.dispose();
    _fastModelController.dispose();
    _restController.dispose();
    _unsplashController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final target = await _settings.calorieTarget();
    final protein = await _settings.proteinTarget();
    final goal = await _settings.goalWeight();
    final goalMode = await _settings.goalMode();
    final tolerance = await _settings.goalTolerance();
    final (below, above) = await _settings.goalRange();
    final volumeTracking = await _settings.volumeTracking();
    final fullScreenAlert = await _settings.fullScreenRestAlert();
    final provider = await _settings.aiProvider();
    final keys = <AiProvider, String>{};
    final models = <AiProvider, String>{};
    final fastModels = <AiProvider, String>{};
    for (final candidate in AiProvider.values) {
      keys[candidate] = await _settings.aiKey(candidate) ?? '';
      models[candidate] = await _settings.aiModel(candidate);
      fastModels[candidate] = await _settings.aiFastModel(candidate);
    }
    final rest = await _settings.restDayCalories();
    final unsplash = await _settings.unsplashKey();
    if (!mounted) return;
    setState(() {
      _targetController.text = target.toString();
      _proteinController.text = protein > 0 ? protein.toString() : '';
      _goalController.text = goal == null
          ? ''
          : Units.fromKg(goal).toStringAsFixed(1);
      _goalMode = goalMode;
      _below = below;
      _above = above;
      _toleranceController.text = tolerance.toString();
      _volumeTracking = volumeTracking;
      _fullScreenAlert = fullScreenAlert;
      _provider = provider;
      _aiKeys = keys;
      _aiModels = models;
      _aiFastModels = fastModels;
      _keyController.text = keys[provider]!;
      _modelController.text = models[provider]!;
      _fastModelController.text = fastModels[provider]!;
      _restController.text = rest?.toString() ?? '';
      _unsplashController.text = unsplash ?? '';
      _loading = false;
    });
  }

  Future<void> _changeWeightUnit(WeightUnit unit) async {
    final shown = double.tryParse(
      _goalController.text.trim().replaceAll(',', '.'),
    );
    final kg = shown == null ? null : Units.toKg(shown);
    await _settings.setWeightUnit(unit);
    if (!mounted) return;
    setState(() {
      if (kg != null) {
        _goalController.text = Units.fromKg(kg).toStringAsFixed(1);
      }
    });
  }

  void _stashProvider() {
    _aiKeys[_provider] = _keyController.text.trim();
    _aiModels[_provider] = _modelController.text.trim();
    _aiFastModels[_provider] = _fastModelController.text.trim();
  }

  void _switchProvider(AiProvider provider) {
    _stashProvider();
    setState(() {
      _provider = provider;
      _keyController.text = _aiKeys[provider] ?? '';
      _modelController.text = _aiModels[provider] ?? '';
      _fastModelController.text = _aiFastModels[provider] ?? '';
      _keyVisible = false;
      _keyController.revealed = false;
    });
    _commitAi();
  }

  void _scheduleGoals() {
    _goalsTimer?.cancel();
    _goalsTimer = Timer(_saveDelay, _commitGoals);
  }

  void _scheduleAi() {
    _aiTimer?.cancel();
    _aiTimer = Timer(_saveDelay, _commitAi);
  }

  Future<void> _commitGoals() async {
    final target = int.tryParse(_targetController.text.trim());
    final proteinText = _proteinController.text.trim();
    final protein = proteinText.isEmpty ? 0 : int.tryParse(proteinText);
    final tolerance = int.tryParse(_toleranceController.text.trim());
    final goalText = _goalController.text.trim().replaceAll(',', '.');
    final goal = goalText.isEmpty ? null : double.tryParse(goalText);
    final goalKg = goal == null ? null : Units.toKg(goal);
    final restText = _restController.text.trim();
    final rest = restText.isEmpty ? null : int.tryParse(restText);

    setState(() {
      _targetError = target == null || target < 500 || target > 20000
          ? 'Enter 500 to 20000'
          : null;
      _proteinError = protein == null || protein < 0 || protein > 1000
          ? 'Enter 0 to 1000'
          : null;
      _toleranceError = tolerance == null || tolerance < 0 || tolerance > 50
          ? 'Enter 0 to 50'
          : null;
      _goalError =
          goalText.isNotEmpty && (goalKg == null || goalKg <= 0 || goalKg > 500)
          ? 'Enter a valid weight'
          : null;
      _restError =
          restText.isNotEmpty && (rest == null || rest < 500 || rest > 20000)
          ? 'Enter 500 to 20000, or leave empty'
          : null;
    });

    if (_targetError == null) await _settings.setCalorieTarget(target!);
    if (_proteinError == null) await _settings.setProteinTarget(protein!);
    if (_goalError == null) await _settings.setGoalWeight(goalKg);
    if (_toleranceError == null) await _settings.setGoalTolerance(tolerance!);
    if (_restError == null) await _settings.setRestDayCalories(rest);
    await _settings.setGoalRange(_below, _above);
    await _settings.setGoalMode(_goalMode);
    await DiaryRepository(AppDatabase.instance).refreshGoal(DateTime.now());
  }

  Future<void> _commitAi() async {
    _stashProvider();
    await _settings.setAiProvider(_provider);
    for (final provider in AiProvider.values) {
      await _commitKey(provider);
      await _settings.setAiModel(provider, _aiModels[provider] ?? '');
      await _settings.setAiFastModel(provider, _aiFastModels[provider] ?? '');
    }
  }

  Future<void> _toggleSecret(SecretController controller) async {
    if (!controller.revealed && !await confirmOwner(context)) return;
    if (!mounted) return;
    setState(() {
      controller.revealed = !controller.revealed;
      if (controller == _keyController) _keyVisible = controller.revealed;
    });
  }

  Future<void> _commitUnsplash() async {
    final key = _unsplashController.text.trim();
    if (key == (await _settings.unsplashKey() ?? '')) return;
    if (key.isEmpty) {
      await _settings.setUnsplashKey('');
      return;
    }
    if (mounted) setState(() => _checkingUnsplash = true);
    final result = await Unsplash.check(key);
    final current = _unsplashController.text.trim() == key;
    if (current && result == KeyCheck.valid) {
      await _settings.setUnsplashKey(key);
    }
    if (!mounted) return;
    setState(() {
      _checkingUnsplash = false;
      if (current) _unsplashStatus = result;
    });
  }

  Future<void> _commitKey(AiProvider provider) async {
    final key = _aiKeys[provider] ?? '';
    if (key == (await _settings.aiKey(provider) ?? '')) return;
    if (key.isEmpty) {
      await _settings.setAiKey(provider, '');
      if (mounted) setState(() => _keyStatus.remove(provider));
      return;
    }
    if (mounted) setState(() => _checkingKey.add(provider));
    final result = await AiKeys.check(provider, key);
    final current = (_aiKeys[provider] ?? '') == key;
    if (current && result == KeyCheck.valid) {
      await _settings.setAiKey(provider, key);
    }
    if (!mounted) return;
    setState(() {
      _checkingKey.remove(provider);
      if (current) _keyStatus[provider] = result;
    });
  }

  Future<String?> _askPassphrase(String title, String helper) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(helper, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _export() =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const ExportPage()));

  Future<void> _import() async {
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;

    var passphrase = '';
    if (_backup.isEncrypted(bytes)) {
      final entered = await _askPassphrase(
        'Encrypted backup',
        'Enter the password you used when exporting.',
      );
      if (entered == null || !mounted) return;
      passphrase = entered;
    }

    setState(() => _busy = true);
    try {
      final plan = await _backup.read(bytes, passphrase: passphrase);
      if (!mounted) return;
      setState(() => _busy = false);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restore backup?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in plan.lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(line),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      setState(() => _busy = true);
      final summary = await _backup.restore(plan);
      _settings.notifyChanged();
      if (!mounted) return;
      setState(() => _busy = false);
      await _load();
      if (!mounted) return;
      _toast('Restored $summary');
    } on BackupException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('Restore failed: $e');
    }
  }

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        centerTitle: true,
        backgroundColor: theme.colorScheme.surface,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _Section(
                  title: 'Goals',
                  children: [
                    TextField(
                      controller: _targetController,
                      onChanged: (_) {
                        setState(() {});
                        _scheduleGoals();
                      },
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Daily calorie target',
                        errorText: _targetError,
                        suffixText: 'kcal',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _proteinController,
                      onChanged: (_) => _scheduleGoals(),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Daily protein target (optional)',
                        errorText: _proteinError,
                        suffixText: 'g',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    WeightField(
                      controller: _goalController,
                      label: 'Goal weight (optional)',
                      onChanged: _scheduleGoals,
                      errorText: _goalError,
                      border: const OutlineInputBorder(),
                      clearable: true,
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<GoalMode>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                      segments: [
                        for (final mode in GoalMode.values)
                          ButtonSegment(
                            value: mode,
                            label: FittedBox(child: Text(mode.label)),
                          ),
                      ],
                      selected: {_goalMode},
                      onSelectionChanged: (selection) {
                        setState(() => _goalMode = selection.first);
                        _commitGoals();
                      },
                    ),
                    const SizedBox(height: 16),
                    if (_goalMode != GoalMode.custom)
                      TextField(
                        controller: _toleranceController,
                        onChanged: (_) {
                          setState(() {});
                          _scheduleGoals();
                        },
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Calorie tolerance',
                          helperText:
                              'How far from the target still counts as met',
                          errorText: _toleranceError,
                          suffixText: '%',
                          border: const OutlineInputBorder(),
                        ),
                      )
                    else if (int.tryParse(_targetController.text.trim())
                        case final target? when target >= 500)
                      CalorieRangeSlider(
                        target: target,
                        below: _below,
                        above: _above,
                        onChanged: (below, above) => setState(() {
                          _below = below;
                          _above = above;
                        }),
                        onChangeEnd: _scheduleGoals,
                      ),
                    const SizedBox(height: 12),
                    _GoalRange(
                      target: int.tryParse(_targetController.text.trim()),
                      tolerance: int.tryParse(_toleranceController.text.trim()),
                      mode: _goalMode,
                      below: _below,
                      above: _above,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _restController,
                      onChanged: (_) => _scheduleGoals(),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Rest day target (optional)',
                        helperText:
                            'Used on days without exercises in your split',
                        errorText: _restError,
                        suffixText: 'kcal',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const _Section(children: [AppearanceSection()]),
                const SizedBox(height: 16),
                _Section(
                  title: 'Units',
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: SegmentedButton<WeightUnit>(
                            segments: [
                              for (final unit in WeightUnit.values)
                                ButtonSegment(
                                  value: unit,
                                  label: Text(unit.label),
                                ),
                            ],
                            selected: {Units.weight},
                            showSelectedIcon: false,
                            onSelectionChanged: (selection) =>
                                _changeWeightUnit(selection.first),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SegmentedButton<LengthUnit>(
                            segments: [
                              for (final unit in LengthUnit.values)
                                ButtonSegment(
                                  value: unit,
                                  label: Text(unit.label),
                                ),
                            ],
                            selected: {Units.length},
                            showSelectedIcon: false,
                            onSelectionChanged: (selection) async {
                              await _settings.setLengthUnit(selection.first);
                              if (mounted) setState(() {});
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _Section(
                  title: 'Training',
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Track sets and volume'),
                      subtitle: const Text(
                        'Log every set. Off logs one value per session.',
                      ),
                      value: _volumeTracking,
                      onChanged: (value) {
                        setState(() => _volumeTracking = value);
                        _settings.setVolumeTracking(value);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Full-screen rest alert'),
                      subtitle: const Text(
                        'Takes over the screen when the phone is locked. Android '
                        'may ask you to allow alarms and full-screen alerts.',
                      ),
                      value: _fullScreenAlert,
                      onChanged: (value) {
                        setState(() => _fullScreenAlert = value);
                        _settings.setFullScreenRestAlert(value);
                        if (value) RestNotifications.instance.allowFullScreen();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _Section(
                  title: 'Food database',
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.inventory_2_outlined),
                      title: const Text('My foods'),
                      subtitle: const Text('Add, edit or delete saved foods'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const FoodsPage()),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.bookmarks_outlined),
                      title: const Text('Meal presets'),
                      subtitle: const Text(
                        'Meals you always make the same way',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const PresetsPage()),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.restaurant_menu),
                      title: const Text('Meals'),
                      subtitle: const Text(
                        'Names offered when you log, in your order',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const MealNamesPage(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _unsplashController,
                      onChanged: (_) {
                        setState(() => _unsplashStatus = null);
                        _unsplashTimer?.cancel();
                        _unsplashTimer = Timer(_saveDelay, _commitUnsplash);
                      },
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        suffixIcon: IconButton(
                          onPressed: () => _toggleSecret(_unsplashController),
                          icon: Icon(
                            _unsplashController.revealed
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                        ),
                        labelText: 'Unsplash access key (optional)',
                        errorText: switch (_unsplashStatus) {
                          KeyCheck.invalid =>
                            'Unsplash rejected this key. Use the Access Key, '
                                'not the Secret key. Not saved.',
                          KeyCheck.unreachable =>
                            'Could not reach Unsplash to check the key. '
                                'Not saved.',
                          _ => null,
                        },
                        errorMaxLines: 3,
                        helperText: _checkingUnsplash
                            ? 'Checking the key…'
                            : _unsplashStatus == KeyCheck.valid
                            ? 'Key works and is saved ✓'
                            : 'Lets you pick food photos from Unsplash. Create '
                                  'a free app at unsplash.com/developers and '
                                  'paste its Access Key (not the Secret key).',
                        helperMaxLines: 3,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _Section(
                  title: 'AI',
                  children: [
                    Text(
                      'Keys are stored encrypted on this device only. '
                      'Get one at ${_provider.keyHost}.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<AiProvider>(
                      segments: [
                        for (final provider in AiProvider.values)
                          ButtonSegment(
                            value: provider,
                            label: Text(provider.label),
                          ),
                      ],
                      selected: {_provider},
                      showSelectedIcon: false,
                      onSelectionChanged: (selection) =>
                          _switchProvider(selection.first),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _modelController,
                      onChanged: (_) => _scheduleAi(),
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: 'Model',
                        hintText: _provider.defaultModel,
                        helperText:
                            'Exact model ID, lowercase with dashes, as listed '
                            'at ${_provider.modelsUrl}. Leave empty for '
                            '${_provider.defaultModel}.',
                        helperMaxLines: 3,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _fastModelController,
                      onChanged: (_) => _scheduleAi(),
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: 'Fast model',
                        hintText: _provider.defaultFastModel,
                        helperText:
                            'A cheaper model for filling in food values. '
                            'Same ID format. Leave empty for '
                            '${_provider.defaultFastModel}.',
                        helperMaxLines: 3,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _keyController,
                      onChanged: (_) {
                        setState(() => _keyStatus.remove(_provider));
                        _scheduleAi();
                      },

                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: '${_provider.label} API key',
                        border: const OutlineInputBorder(),
                        helperText: _checkingKey.contains(_provider)
                            ? 'Checking the key…'
                            : _keyStatus[_provider] == KeyCheck.valid
                            ? 'Key works and is saved ✓'
                            : null,
                        errorText: switch (_keyStatus[_provider]) {
                          final KeyCheck result =>
                            AiKeys.problem(result, _provider) == null
                                ? null
                                : '${AiKeys.problem(result, _provider)} '
                                      'Not saved.',
                          null => null,
                        },
                        errorMaxLines: 3,
                        suffixIcon: IconButton(
                          onPressed: () => _toggleSecret(_keyController),
                          icon: Icon(
                            _keyVisible
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _Section(
                  title: 'Server',
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.dns_outlined),
                      title: const Text('Self-hosted server'),
                      subtitle: const Text(
                        'Sync your data so AI apps can read it',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ServerPage()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _Section(
                  title: 'Backup',
                  children: [
                    Text(
                      'Export selected data to a file, or restore from one.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _export,
                            icon: const Icon(Icons.upload_file),
                            label: const Text('Export'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _import,
                            icon: const Icon(Icons.download),
                            label: const Text('Restore'),
                          ),
                        ),
                      ],
                    ),
                    if (_busy)
                      const Padding(
                        padding: EdgeInsets.only(top: 16),
                        child: LinearProgressIndicator(),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const _Section(title: 'Updates', children: [UpdatesSection()]),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.explore_outlined),
                  title: const Text('Replay intro'),
                  onTap: () => coachMarkRequests.value++,
                ),
                const SizedBox(height: 32),
              ],
            ),
    );
  }
}

class _GoalRange extends StatelessWidget {
  const _GoalRange({
    required this.target,
    required this.tolerance,
    required this.mode,
    required this.below,
    required this.above,
  });

  final int? target;
  final int? tolerance;
  final GoalMode mode;
  final int below;
  final int above;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (target == null || tolerance == null) return const SizedBox.shrink();
    final (low, high) = goalRange(
      DayGoal(
        calories: target!,
        protein: 0,
        mode: mode,
        tolerance: tolerance!,
        below: below,
        above: above,
      ),
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.track_changes, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'A day counts as met between '),
                  TextSpan(
                    text: '${low.round()} and ${high.round()} kcal',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(
                    text: switch (mode) {
                      GoalMode.cut => '. Under target is fine while cutting.',
                      GoalMode.bulk => '. Over target is fine while bulking.',
                      GoalMode.maintain || GoalMode.custom => '.',
                    },
                  ),
                ],
              ),
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Text(title!, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
            ],
            ...children,
          ],
        ),
      ),
    );
  }
}
