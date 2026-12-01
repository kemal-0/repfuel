import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AppRelease {
  const AppRelease({
    required this.version,
    required this.pageUrl,
    this.apkUrl,
    this.notes = '',
  });

  final String version;
  final String pageUrl;
  final String? apkUrl;
  final String notes;

  String get downloadUrl => apkUrl ?? pageUrl;

  static AppRelease? fromJson(Map<String, dynamic> json) {
    final tag = json['tag_name'];
    final page = json['html_url'];
    if (tag is! String || page is! String) return null;
    String? apk;
    for (final asset in (json['assets'] as List? ?? const [])) {
      if (asset is! Map) continue;
      final name = asset['name'];
      final url = asset['browser_download_url'];
      if (name is String && name.endsWith('.apk') && url is String) {
        apk = url;
        break;
      }
    }
    return AppRelease(
      version: tag.replaceFirst(RegExp('^v'), ''),
      pageUrl: page,
      apkUrl: apk,
      notes: (json['body'] as String? ?? '').trim(),
    );
  }
}

enum UpdateStatus { available, upToDate, noReleases, failed }

class UpdateResult {
  const UpdateResult(this.status, {this.installed, this.release});

  final UpdateStatus status;
  final String? installed;
  final AppRelease? release;
}

class UpdateChecker {
  static const repo = 'kemal-0/repfuel';
  static const releasesUrl = 'https://github.com/$repo/releases';
  static const _channel = MethodChannel('custom_tracker/app');
  static const _kAuto = 'update_auto_check';
  static const _kCheckedAt = 'update_checked_at';
  static const _kSkipped = 'update_skipped_version';
  static const _interval = Duration(hours: 24);

  static Future<String> Function() installedVersion = _nativeVersion;
  static Future<AppRelease?> Function() latest = _fetchLatest;
  static Future<bool> Function(String url) open = _nativeOpen;

  static Future<String> _nativeVersion() async =>
      (await _channel.invokeMethod<String>('version'))!;

  static Future<bool> _nativeOpen(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', url) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<AppRelease?> _fetchLatest() async {
    final response = await http
        .get(
          Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
          headers: const {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'Repfuel',
          },
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw http.ClientException('GitHub returned ${response.statusCode}');
    }
    final release = AppRelease.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
    if (release == null) throw const FormatException('Unexpected release');
    return release;
  }

  static int compare(String a, String b) {
    List<int> parts(String v) => v
        .replaceFirst(RegExp('^v'), '')
        .split(RegExp(r'[+-]'))
        .first
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();
    final x = parts(a);
    final y = parts(b);
    for (var i = 0; i < x.length || i < y.length; i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d.sign;
    }
    return 0;
  }

  static Future<UpdateResult> check() async {
    String? installed;
    try {
      installed = await installedVersion();
      final release = await latest();
      if (release == null) {
        return UpdateResult(UpdateStatus.noReleases, installed: installed);
      }
      final newer = compare(release.version, installed) > 0;
      return UpdateResult(
        newer ? UpdateStatus.available : UpdateStatus.upToDate,
        installed: installed,
        release: release,
      );
    } catch (_) {
      return UpdateResult(UpdateStatus.failed, installed: installed);
    }
  }

  static Future<bool> autoEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kAuto) ?? true;
  }

  static Future<void> setAutoEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAuto, value);
  }

  static Future<void> checkInBackground(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_kAuto) ?? true)) return;
    final last = prefs.getInt(_kCheckedAt);
    final now = DateTime.now();
    if (last != null &&
        now.difference(DateTime.fromMillisecondsSinceEpoch(last)) <
            _interval) {
      return;
    }
    final result = await check();
    if (result.status == UpdateStatus.failed) return;
    await prefs.setInt(_kCheckedAt, now.millisecondsSinceEpoch);
    final release = result.release;
    if (result.status != UpdateStatus.available || release == null) return;
    if (prefs.getString(_kSkipped) == release.version) return;
    if (!context.mounted) return;
    await showUpdateDialog(context, result, allowSkip: true);
  }

  static Future<void> showUpdateDialog(
    BuildContext context,
    UpdateResult result, {
    bool allowSkip = false,
  }) async {
    final release = result.release!;
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Repfuel ${release.version} is out'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You have ${result.installed}. Download the APK and open it '
                'to install over this one. Your data stays.',
              ),
              if (release.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  release.notes.length > 800
                      ? '${release.notes.substring(0, 800)}…'
                      : release.notes,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        actions: [
          if (allowSkip)
            TextButton(
              onPressed: () => Navigator.pop(context, 'skip'),
              child: const Text('Skip this version'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'download'),
            child: const Text('Download'),
          ),
        ],
      ),
    );
    if (action == 'skip') {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kSkipped, release.version);
    } else if (action == 'download') {
      final opened = await open(release.downloadUrl);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text('Open ${release.pageUrl} in a browser.')),
          );
      }
    }
  }
}
