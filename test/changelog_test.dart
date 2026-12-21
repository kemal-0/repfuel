import 'dart:io';

import 'package:custom_tracker/shared/changelog.dart';
import 'package:custom_tracker/shared/update_checker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const sample = '''
# Changelog

## 1.2.0

- Newest thing
  that wraps.

## v1.1.0
- Middle thing

## 1.0.0
- First
''';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Changelog.load = () async => sample;
  });

  test('parses versions and wrapped items', () {
    final entries = Changelog.parse(sample);
    expect(entries.map((e) => e.version), ['1.2.0', '1.1.0', '1.0.0']);
    expect(entries.first.items, ['Newest thing that wraps.']);
  });

  test('the bundled changelog has a section for the pubspec version', () {
    final version = RegExp(
      r'^version: ([\d.]+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    final entries = Changelog.parse(File('CHANGELOG.md').readAsStringSync());
    expect(entries.first.version, version);
    expect(entries.first.items, isNotEmpty);
  });

  test('unseen covers every version since the last one seen', () {
    final all = Changelog.parse(sample);
    List<String> versions(String installed, String? seen) =>
        Changelog.unseen(all, installed, seen).map((e) => e.version).toList();
    expect(versions('1.2.0', '1.0.0'), ['1.2.0', '1.1.0']);
    expect(versions('1.1.0', '1.0.0'), ['1.1.0']);
    expect(versions('1.2.0', null), ['1.2.0']);
    expect(versions('1.2.0', '1.2.0'), isEmpty);
  });

  Future<BuildContext> host(WidgetTester tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const Scaffold();
          },
        ),
      ),
    );
    return ctx;
  }

  testWidgets('shows what is new once after an update', (tester) async {
    SharedPreferences.setMockInitialValues({'changelog_seen_version': '1.0.0'});
    UpdateChecker.installedVersion = () async => '1.2.0';
    final ctx = await host(tester);
    Changelog.showIfUpdated(ctx);
    await tester.pumpAndSettle();
    expect(find.text("What's new"), findsOneWidget);
    expect(find.text('Middle thing'), findsOneWidget);
    expect(find.text('First'), findsNothing);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    Changelog.showIfUpdated(ctx);
    await tester.pumpAndSettle();
    expect(find.text("What's new"), findsNothing);
  });

  testWidgets('a fresh install marks the version as seen', (tester) async {
    UpdateChecker.installedVersion = () async => '1.2.0';
    final ctx = await host(tester);
    await tester.runAsync(Changelog.markSeen);
    Changelog.showIfUpdated(ctx);
    await tester.pumpAndSettle();
    expect(find.text("What's new"), findsNothing);
  });

  testWidgets('changelog page lists every version', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ChangelogPage()));
    await tester.pumpAndSettle();
    expect(find.text('1.2.0'), findsOneWidget);
    expect(find.text('1.0.0'), findsOneWidget);
  });
}
