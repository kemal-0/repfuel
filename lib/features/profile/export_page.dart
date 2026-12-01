import 'dart:async';

import 'package:custom_tracker/shared/data/backup_service.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

String formatBackupSize(int bytes) {
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).clamp(0.1, double.infinity).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class ExportPage extends StatefulWidget {
  const ExportPage({super.key});

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  static final _backup = BackupService.instance;

  final _passwordController = TextEditingController();
  final Set<BackupSection> _sections = {...BackupSection.values};

  DateTimeRange? _range;
  Timer? _debounce;
  int _generation = 0;
  int? _size;
  String? _sizeError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _estimate();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _passwordController.dispose();
    super.dispose();
  }

  BackupOptions get _options => BackupOptions(
    sections: {..._sections},
    from: _range?.start,
    to: _range?.end,
  );

  void _estimate() {
    _debounce?.cancel();
    final generation = ++_generation;
    setState(() {
      _size = null;
      _sizeError = null;
    });
    if (_sections.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final size = await _backup.estimateSize(_options);
        if (!mounted || generation != _generation) return;
        setState(() => _size = size);
      } catch (e) {
        if (!mounted || generation != _generation) return;
        setState(() => _sizeError = e.toString());
      }
    });
  }

  void _toggle(BackupSection section, bool on) {
    setState(() => on ? _sections.add(section) : _sections.remove(section));
    _estimate();
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    setState(() => _range = picked);
    _estimate();
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final file = await _backup.export(
        _options,
        passphrase: _passwordController.text,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Personal Training Tracker backup',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  String get _sizeText {
    if (_sections.isEmpty) return 'Select at least one section';
    if (_sizeError != null) return _sizeError!;
    final size = _size;
    return size == null
        ? 'Calculating size...'
        : 'About ${formatBackupSize(size)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final range = _range;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Export'),
        centerTitle: true,
        backgroundColor: theme.colorScheme.surface,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Include', style: theme.textTheme.titleMedium),
          for (final section in BackupSection.values)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(section.label),
              subtitle: Text(_hint(section)),
              value: _sections.contains(section),
              onChanged: _busy ? null : (on) => _toggle(section, on ?? false),
            ),
          const SizedBox(height: 16),
          Text('Date range', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Applies to diary, weights, measurements and logged sets.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _pickRange,
                  icon: const Icon(Icons.date_range),
                  label: Text(
                    range == null
                        ? 'All time'
                        : '${dayKey(range.start)} to ${dayKey(range.end)}',
                  ),
                ),
              ),
              if (range != null)
                IconButton(
                  tooltip: 'All time',
                  onPressed: _busy
                      ? null
                      : () {
                          setState(() => _range = null);
                          _estimate();
                        },
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _passwordController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password (optional)',
              helperText:
                  'Set a password to encrypt the backup. It cannot be '
                  'recovered if you forget it.',
              helperMaxLines: 3,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          Text(_sizeText, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy || _sections.isEmpty ? null : _export,
            icon: const Icon(Icons.upload_file),
            label: const Text('Export'),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: LinearProgressIndicator(),
            ),
        ],
      ),
    );
  }

  static String _hint(BackupSection section) => switch (section) {
    BackupSection.foods => 'All saved foods and presets',
    BackupSection.diary => 'Entries and daily goals, with the foods they use',
    BackupSection.images => 'Photos of the included foods and presets',
    BackupSection.weights => 'Weigh-ins',
    BackupSection.measurements => 'Body measurements',
    BackupSection.training => 'Program, days, exercises and logged sets',
    BackupSection.settings => 'Targets and preferences, never API keys',
  };
}
