import 'dart:async';

import 'package:custom_tracker/app/coach_marks.dart';
import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/profile/appearance_section.dart';
import 'package:custom_tracker/features/profile/export_page.dart';
import 'package:custom_tracker/features/profile/foods_page.dart';
import 'package:custom_tracker/shared/ai/ai_provider.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/backup_service.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/notifications.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:file_picker/file_picker.dart';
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
  final _keyController = TextEditingController();
  final _modelController = TextEditingController();

  GoalMode _goalMode = GoalMode.maintain;
  bool _volumeTracking = true;
  bool _fullScreenAlert = false;
  String? _targetError;
  String? _proteinError;
  String? _toleranceError;
  String? _goalError;
  AiProvider _provider = AiProvider.claude;
  Map<AiProvider, String> _aiKeys = {};
  Map<AiProvider, String> _aiModels = {};

  bool _loading = true;
  bool _keyVisible = false;
  bool _busy = false;
  Timer? _goalsTimer;
  Timer? _aiTimer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _goalsTimer?.cancel();
    _aiTimer?.cancel();
    _targetController.dispose();
    _proteinController.dispose();
    _goalController.dispose();
    _toleranceController.dispose();
    _keyController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final target = await _settings.calorieTarget();
    final protein = await _settings.proteinTarget();
    final goal = await _settings.goalWeight();
    final goalMode = await _settings.goalMode();
    final tolerance = await _settings.goalTolerance();
    final volumeTracking = await _settings.volumeTracking();
    final fullScreenAlert = await _settings.fullScreenRestAlert();
    final provider = await _settings.aiProvider();
    final keys = <AiProvider, String>{};
    final models = <AiProvider, String>{};
    for (final candidate in AiProvider.values) {
      keys[candidate] = await _settings.aiKey(candidate) ?? '';
      models[candidate] = await _settings.aiModel(candidate);
    }
    if (!mounted) return;
    setState(() {
      _targetController.text = target.toString();
      _proteinController.text = protein > 0 ? protein.toString() : '';
      _goalController.text = goal == null
          ? ''
          : Units.fromKg(goal).toStringAsFixed(1);
      _goalMode = goalMode;
      _toleranceController.text = tolerance.toString();
      _volumeTracking = volumeTracking;
      _fullScreenAlert = fullScreenAlert;
      _provider = provider;
      _aiKeys = keys;
      _aiModels = models;
      _keyController.text = keys[provider]!;
      _modelController.text = models[provider]!;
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
  }

  void _switchProvider(AiProvider provider) {
    _stashProvider();
    setState(() {
      _provider = provider;
      _keyController.text = _aiKeys[provider] ?? '';
      _modelController.text = _aiModels[provider] ?? '';
      _keyVisible = false;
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
    });

    if (_targetError == null) await _settings.setCalorieTarget(target!);
    if (_proteinError == null) await _settings.setProteinTarget(protein!);
    if (_goalError == null) await _settings.setGoalWeight(goalKg);
    if (_toleranceError == null) await _settings.setGoalTolerance(tolerance!);
    await _settings.setGoalMode(_goalMode);
    await DiaryRepository(AppDatabase.instance).refreshGoal(DateTime.now());
  }

  Future<void> _commitAi() async {
    _stashProvider();
    await _settings.setAiProvider(_provider);
    for (final provider in AiProvider.values) {
      await _settings.setAiKey(provider, _aiKeys[provider] ?? '');
      await _settings.setAiModel(provider, _aiModels[provider] ?? '');
    }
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

  void _toast(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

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
                      onChanged: (_) => _scheduleGoals(),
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
                    TextField(
                      controller: _goalController,
                      onChanged: (_) => _scheduleGoals(),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Goal weight (optional)',
                        errorText: _goalError,
                        suffixText: Units.weight.label,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<GoalMode>(
                      segments: [
                        for (final mode in GoalMode.values)
                          ButtonSegment(value: mode, label: Text(mode.label)),
                      ],
                      selected: {_goalMode},
                      onSelectionChanged: (selection) {
                        setState(() => _goalMode = selection.first);
                        _commitGoals();
                      },
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _toleranceController,
                      onChanged: (_) => _scheduleGoals(),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Calorie tolerance',
                        helperText:
                            'How far from the target still counts as met',
                        errorText: _toleranceError,
                        suffixText: '%',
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
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _keyController,
                      onChanged: (_) => _scheduleAi(),
                      obscureText: !_keyVisible,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: '${_provider.label} API key',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () =>
                              setState(() => _keyVisible = !_keyVisible),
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
