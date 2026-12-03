import 'package:custom_tracker/features/diary/data/day_goal.dart';
import 'package:custom_tracker/features/setup/energy.dart';
import 'package:custom_tracker/features/setup/setup_page.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/ai/ai_provider.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/units.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void enterWeight(WidgetTester tester, Finder field, String text) =>
    tester.widget<TextField>(field).controller!.text = text;

void main() {
  final settings = SettingsStore.instance;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.deleteDatabase(
      join(await getDatabasesPath(), 'calory_tracker.db'),
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    AiKeys.check = (_, _) async => KeyCheck.valid;
    final db = await AppDatabase.instance.database;
    await db.delete('entries');
    await db.delete('foods');
    await db.delete('set_logs');
    await db.delete('day_goals');
  });

  tearDown(() {
    Units.weight = WeightUnit.kg;
    Units.length = LengthUnit.cm;
  });

  group('existing install', () {
    test('fresh install runs setup', () async {
      expect(await settings.setupDone(), isFalse);
    });

    test('saved calorie target counts as done', () async {
      SharedPreferences.setMockInitialValues({'calorie_target': 2400});
      expect(await settings.setupDone(), isTrue);
    });

    test('a food counts as done', () async {
      final db = await AppDatabase.instance.database;
      await db.insert('foods', {
        'name': 'Milk',
        'calories_per_100g': 60,
        'protein_per_100g': 3,
      });
      expect(await settings.setupDone(), isTrue);
    });

    test('decision function', () {
      bool done({bool f = false, bool t = false, bool d = false}) =>
          isSetupDone(flagged: f, hasTarget: t, hasData: d);
      expect(done(), isFalse);
      expect(done(f: true), isTrue);
      expect(done(t: true), isTrue);
      expect(done(d: true), isTrue);
    });
  });

  group('energy', () {
    test('Mifflin-St Jeor', () {
      expect(mifflinStJeor(sex: Sex.male, kg: 80, cm: 180, age: 30), 1780);
      expect(mifflinStJeor(sex: Sex.female, kg: 60, cm: 165, age: 30), 1320.25);
    });

    test('goal shifts the suggestion', () {
      int at(GoalMode mode) => suggestedCalories(
        bmr: 1780,
        activity: ActivityLevel.moderate,
        mode: mode,
      );
      expect(at(GoalMode.maintain), 2760);
      expect(at(GoalMode.cut), lessThan(at(GoalMode.maintain)));
      expect(at(GoalMode.bulk), greaterThan(at(GoalMode.maintain)));
    });
  });

  group('validation', () {
    test('calorie target', () {
      expect(validateCalorieTarget('499'), isNotNull);
      expect(validateCalorieTarget('500'), isNull);
      expect(validateCalorieTarget('20000'), isNull);
      expect(validateCalorieTarget('20001'), isNotNull);
      expect(validateCalorieTarget(''), isNotNull);
    });

    test('protein target', () {
      expect(validateProteinTarget(''), isNull);
      expect(validateProteinTarget('0'), isNull);
      expect(validateProteinTarget('1000'), isNull);
      expect(validateProteinTarget('1001'), isNotNull);
      expect(validateProteinTarget('-1'), isNotNull);
    });

    test('tolerance', () {
      expect(validateTolerance('0'), isNull);
      expect(validateTolerance('50'), isNull);
      expect(validateTolerance('51'), isNotNull);
      expect(validateTolerance('x'), isNotNull);
    });
  });

  group('wizard', () {
    Future<void> open(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        home: SetupPage(next: (_) => const Scaffold(body: Text('shell'))),
      ),
    );

    Future<void> tap(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('finishing saves the chosen values', (tester) async {
      await open(tester);
      await tap(tester, "Let's go");

      await tap(tester, 'lb');
      await tap(tester, 'in');
      await tap(tester, 'Next');

      await tap(tester, 'Bulk');
      await tester.enterText(find.byType(TextField).at(0), '2600');
      await tester.enterText(find.byType(TextField).at(1), '160');
      await tester.enterText(find.byType(TextField).at(2), '8');
      await tap(tester, 'Next');
      expect(find.text('Starter foods'), findsOneWidget);
      await tap(tester, 'Next');

      await tap(tester, 'OpenAI');
      await tester.enterText(find.byType(TextField), 'sk-test');
      await tap(tester, 'Finish');

      expect(find.text('shell'), findsOneWidget);
      expect(await settings.calorieTarget(), 2600);
      expect(await settings.proteinTarget(), 160);
      expect(await settings.goalTolerance(), 8);
      expect(await settings.goalMode(), GoalMode.bulk);
      expect(Units.weight, WeightUnit.lb);
      expect(Units.length, LengthUnit.inch);
      expect(await settings.aiProvider(), AiProvider.openai);
      expect(await settings.aiKey(AiProvider.openai), 'sk-test');
      expect(await settings.setupDone(), isTrue);
    });

    testWidgets('body stats suggest a target from BMR', (tester) async {
      await open(tester);
      await tap(tester, "Let's go");
      await tester.enterText(find.byType(TextField).at(0), '30');
      await tester.enterText(find.byType(TextField).at(1), '180');
      enterWeight(tester, find.byType(TextField).at(2), '80');
      await tap(tester, 'Mostly sitting');
      await tap(tester, 'Next');

      final bmr = mifflinStJeor(sex: Sex.male, kg: 80, cm: 180, age: 30);
      final expected = suggestedCalories(
        bmr: bmr,
        activity: ActivityLevel.sedentary,
        mode: GoalMode.maintain,
      );
      expect(find.text('$expected'), findsWidgets);
      await tap(tester, 'Next');
      await tap(tester, 'Next');
      await tap(tester, 'Skip');
      expect(await settings.calorieTarget(), expected);
      expect(await settings.proteinTarget(), 144);
    });

    testWidgets('invalid goals block Next and show errors', (tester) async {
      await open(tester);
      await tap(tester, "Let's go");
      await tap(tester, 'Next');
      await tester.enterText(find.byType(TextField).at(0), '100');
      await tap(tester, 'Next');

      expect(find.text('Enter a number from 500 to 20000'), findsOneWidget);
      expect(find.text('Step 3 of 5'), findsOneWidget);
    });

    testWidgets('skipping the wizard keeps defaults', (tester) async {
      await open(tester);
      await tap(tester, 'Skip setup');

      expect(find.text('shell'), findsOneWidget);
      expect(await settings.calorieTarget(), 2000);
      expect(await settings.goalMode(), GoalMode.maintain);
      expect(await settings.setupDone(), isTrue);
    });

    testWidgets('a rejected key keeps you on the AI step', (tester) async {
      AiKeys.check = (_, _) async => KeyCheck.invalid;
      await open(tester);
      await tap(tester, "Let's go");
      await tap(tester, 'Next');
      await tap(tester, 'Next');
      await tap(tester, 'Next');
      await tester.enterText(find.byType(TextField), 'sk-wrong');
      await tap(tester, 'Finish');

      expect(find.text('shell'), findsNothing);
      expect(find.textContaining('rejected this key'), findsOneWidget);
      expect(await settings.aiKey(AiProvider.claude), isNull);
      expect(await tester.runAsync(settings.setupDone), isFalse);
    });

    testWidgets('skipping AI saves goals but no key', (tester) async {
      await open(tester);
      await tap(tester, "Let's go");
      await tap(tester, 'Next');
      await tester.enterText(find.byType(TextField).at(0), '2300');
      await tap(tester, 'Next');
      await tap(tester, 'Next');
      await tester.enterText(find.byType(TextField), 'sk-test');
      await tap(tester, 'Skip');

      expect(await settings.calorieTarget(), 2300);
      expect(await settings.aiKey(AiProvider.claude), isNull);
    });
  });
}
