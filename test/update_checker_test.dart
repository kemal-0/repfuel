import 'package:custom_tracker/features/profile/updates_section.dart';
import 'package:custom_tracker/shared/update_checker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UpdateChecker.installedVersion = () async => '1.0.0';
  });

  test('compares versions numerically', () {
    expect(UpdateChecker.compare('v1.10.0', '1.9.3'), 1);
    expect(UpdateChecker.compare('1.0.0', '1.0'), 0);
    expect(UpdateChecker.compare('1.0.0+2', '1.0.0'), 0);
    expect(UpdateChecker.compare('0.9', '1.0.0'), -1);
  });

  test('parses a release and picks the apk asset', () {
    final release = AppRelease.fromJson({
      'tag_name': 'v1.2.0',
      'html_url': 'https://github.com/kemal-0/repfuel/releases/tag/v1.2.0',
      'body': 'Fixes',
      'assets': [
        {'name': 'notes.txt', 'browser_download_url': 'https://x/notes.txt'},
        {'name': 'repfuel.apk', 'browser_download_url': 'https://x/r.apk'},
      ],
    })!;
    expect(release.version, '1.2.0');
    expect(release.downloadUrl, 'https://x/r.apk');
  });

  test('reports status for newer, same and missing releases', () async {
    UpdateChecker.latest = () async =>
        const AppRelease(version: '1.1.0', pageUrl: 'p');
    expect((await UpdateChecker.check()).status, UpdateStatus.available);
    UpdateChecker.latest = () async =>
        const AppRelease(version: '1.0.0', pageUrl: 'p');
    expect((await UpdateChecker.check()).status, UpdateStatus.upToDate);
    UpdateChecker.latest = () async => null;
    expect((await UpdateChecker.check()).status, UpdateStatus.noReleases);
    UpdateChecker.latest = () async => throw Exception('offline');
    expect((await UpdateChecker.check()).status, UpdateStatus.failed);
  });

  testWidgets('manual check offers the download and opens it', (tester) async {
    String? opened;
    UpdateChecker.latest = () async =>
        const AppRelease(version: '1.1.0', pageUrl: 'p', apkUrl: 'a.apk');
    UpdateChecker.open = (url) async {
      opened = url;
      return true;
    };
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: UpdatesSection())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Repfuel 1.0.0'), findsOneWidget);
    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();
    expect(find.text('Repfuel 1.1.0 is out'), findsOneWidget);
    expect(find.text('Skip this version'), findsNothing);
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(opened, 'a.apk');
  });

  testWidgets('auto check waits a day and respects skipped versions', (
    tester,
  ) async {
    var calls = 0;
    UpdateChecker.latest = () async {
      calls++;
      return const AppRelease(version: '1.1.0', pageUrl: 'p');
    };
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    UpdateChecker.checkInBackground(ctx);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip this version'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('update_checked_at');
    UpdateChecker.checkInBackground(ctx);
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Repfuel 1.1.0 is out'), findsNothing);
    UpdateChecker.checkInBackground(ctx);
    await tester.pumpAndSettle();
    expect(calls, 2);
  });
}
