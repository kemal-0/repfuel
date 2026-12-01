import 'package:custom_tracker/shared/update_checker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChangelogEntry {
  const ChangelogEntry(this.version, this.items);

  final String version;
  final List<String> items;
}

class Changelog {
  static const _kSeen = 'changelog_seen_version';

  static Future<String> Function() load = () =>
      rootBundle.loadString('CHANGELOG.md');

  static List<ChangelogEntry> parse(String text) {
    final entries = <ChangelogEntry>[];
    String? version;
    var items = <String>[];
    void close() {
      if (version != null) entries.add(ChangelogEntry(version, items));
    }

    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      if (line.startsWith('## ')) {
        close();
        version = line.substring(3).trim().replaceFirst(RegExp('^v'), '');
        items = [];
      } else if (version != null && line.startsWith('- ')) {
        items.add(line.substring(2).trim());
      } else if (version != null && line.startsWith('  ') && items.isNotEmpty) {
        items[items.length - 1] = '${items.last} ${line.trim()}';
      }
    }
    close();
    return entries;
  }

  static Future<List<ChangelogEntry>> entries() async {
    try {
      return parse(await load());
    } catch (_) {
      return const [];
    }
  }

  static List<ChangelogEntry> unseen(
    List<ChangelogEntry> all,
    String installed,
    String? seen,
  ) => all.where((e) {
    if (UpdateChecker.compare(e.version, installed) > 0) return false;
    if (seen == null) return UpdateChecker.compare(e.version, installed) == 0;
    return UpdateChecker.compare(e.version, seen) > 0;
  }).toList();

  static Future<void> markSeen() async {
    try {
      final installed = await UpdateChecker.installedVersion();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kSeen, installed);
    } catch (_) {}
  }

  static Future<void> showIfUpdated(BuildContext context) async {
    final String installed;
    try {
      installed = await UpdateChecker.installedVersion();
    } catch (_) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getString(_kSeen);
    if (seen == installed) return;
    await prefs.setString(_kSeen, installed);
    final fresh = unseen(await entries(), installed, seen);
    if (fresh.isEmpty || !context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _WhatsNewSheet(entries: fresh),
    );
  }
}

class _WhatsNewSheet extends StatelessWidget {
  const _WhatsNewSheet({required this.entries});

  final List<ChangelogEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text("What's new", style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: ChangelogList(
                    entries: entries,
                    showVersions: entries.length > 1,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Got it'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChangelogList extends StatelessWidget {
  const ChangelogList({
    super.key,
    required this.entries,
    this.showVersions = true,
  });

  final List<ChangelogEntry> entries;
  final bool showVersions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in entries) ...[
          if (showVersions)
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                entry.version,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          for (final item in entry.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(item)),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class ChangelogPage extends StatelessWidget {
  const ChangelogPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Changelog')),
      body: FutureBuilder<List<ChangelogEntry>>(
        future: Changelog.entries(),
        builder: (context, snapshot) {
          final entries = snapshot.data;
          if (entries == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [ChangelogList(entries: entries)],
          );
        },
      ),
    );
  }
}
