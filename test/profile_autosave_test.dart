import 'package:custom_tracker/features/profile/profile_page.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/ai/ai_provider.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/widgets/image_source_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final settings = SettingsStore.instance;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.deleteDatabase(
      join(await getDatabasesPath(), 'calory_tracker.db'),
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Finder calories() => find.widgetWithText(TextField, 'Daily calorie target');

  testWidgets('a valid value saves without a button', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
    await settle(tester);

    expect(find.widgetWithText(FilledButton, 'Save goals'), findsNothing);
    await tester.enterText(calories(), '2500');
    await settle(tester);

    expect(await tester.runAsync(settings.calorieTarget), 2500);
  });

  testWidgets('an invalid value shows an error and is not saved', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
    await settle(tester);

    await tester.enterText(calories(), '12');
    await settle(tester);

    expect(find.text('Enter 500 to 20000'), findsOneWidget);
    expect(await tester.runAsync(settings.calorieTarget), 2000);
  });

  testWidgets('an API key is saved only after it checks out', (tester) async {
    AiKeys.check = (_, key) async =>
        key == 'good' ? KeyCheck.valid : KeyCheck.invalid;
    addTearDown(() => AiKeys.check = (_, _) async => KeyCheck.valid);
    await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
    await settle(tester);
    final field = find.widgetWithText(TextField, 'Claude API key');
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.enterText(field, 'bad');
    await settle(tester);
    expect(
      await tester.runAsync(() => settings.aiKey(AiProvider.claude)),
      isNull,
    );
    expect(find.textContaining('rejected this key'), findsOneWidget);

    await tester.enterText(field, 'good');
    await settle(tester);
    expect(
      await tester.runAsync(() => settings.aiKey(AiProvider.claude)),
      'good',
    );
    expect(find.text('Key works and is saved ✓'), findsOneWidget);
  });

  testWidgets('an Unsplash key is saved only after it checks out', (
    tester,
  ) async {
    Unsplash.check = (key) async =>
        key == 'good' ? KeyCheck.valid : KeyCheck.invalid;
    addTearDown(() => Unsplash.check = (_) async => KeyCheck.valid);
    await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
    await settle(tester);
    final field = find.widgetWithText(
      TextField,
      'Unsplash access key (optional)',
    );
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.enterText(field, 'bad');
    await settle(tester);
    expect(await tester.runAsync(settings.unsplashKey), isNull);
    expect(find.textContaining('Unsplash rejected this key'), findsOneWidget);

    await tester.enterText(field, 'good');
    await settle(tester);
    expect(await tester.runAsync(settings.unsplashKey), 'good');
  });
}
