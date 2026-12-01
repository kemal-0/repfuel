import 'package:custom_tracker/shared/changelog.dart';
import 'package:custom_tracker/shared/update_checker.dart';
import 'package:flutter/material.dart';

class UpdatesSection extends StatefulWidget {
  const UpdatesSection({super.key});

  @override
  State<UpdatesSection> createState() => _UpdatesSectionState();
}

class _UpdatesSectionState extends State<UpdatesSection> {
  bool _auto = true;
  bool _checking = false;
  String? _version;
  String? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auto = await UpdateChecker.autoEnabled();
    String? version;
    try {
      version = await UpdateChecker.installedVersion();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _auto = auto;
      _version = version;
    });
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _status = null;
    });
    final result = await UpdateChecker.check();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _version = result.installed ?? _version;
      _status = switch (result.status) {
        UpdateStatus.available => null,
        UpdateStatus.upToDate => 'You have the latest version.',
        UpdateStatus.noReleases => 'No releases published yet.',
        UpdateStatus.failed => "Couldn't reach GitHub. Try again later.",
      };
    });
    if (result.status == UpdateStatus.available) {
      await UpdateChecker.showUpdateDialog(context, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _version == null ? 'Repfuel' : 'Repfuel $_version',
          style: theme.textTheme.bodyMedium,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Check for updates automatically'),
          subtitle: const Text('Once a day, from GitHub releases'),
          value: _auto,
          onChanged: (value) {
            setState(() => _auto = value);
            UpdateChecker.setAutoEnabled(value);
          },
        ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _checking ? null : _check,
                icon: const Icon(Icons.system_update),
                label: Text(_checking ? 'Checking…' : 'Check now'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ChangelogPage()),
                ),
                icon: const Icon(Icons.history),
                label: const Text('Changelog'),
              ),
            ),
          ],
        ),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_status!, style: theme.textTheme.bodySmall),
          ),
      ],
    );
  }
}
