import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:custom_tracker/features/profile/server_page.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/server_sync.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

String code(Map<String, String> json) =>
    pairingPrefix + base64Url.encode(utf8.encode(jsonEncode(json)));

void main() {
  late Directory temp;
  final requests = <http.Request>[];
  var status = 200;

  ServerSync build() => ServerSync(
    tempDir: () async => temp,
    client: () => MockClient((request) async {
      requests.add(request);
      return http.Response(
        status == 200
            ? '{"ok":true}'
            : '{"message":"Schema version 3 is too old."}',
        status,
      );
    }),
  );

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.deleteDatabase(
      join(await getDatabasesPath(), 'calory_tracker.db'),
    );
    temp = await Directory.systemTemp.createTemp('repfuel-sync');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    requests.clear();
    status = 200;
  });

  group('pairing codes', () {
    test('reads the admin page code', () {
      final pairing = ServerPairing.parse(
        '  ${code({'server': 'https://repfuel.example.com', 'token': 'abc'})}\n',
      );
      expect(pairing?.server.toString(), 'https://repfuel.example.com');
      expect(pairing?.token, 'abc');
    });

    test('rejects other text and plain http to public hosts', () {
      expect(ServerPairing.parse('hello'), isNull);
      expect(ServerPairing.parse('${pairingPrefix}xyz'), isNull);
      expect(
        ServerPairing.parse(
          code({'server': 'http://example.com', 'token': 'a'}),
        ),
        isNull,
      );
      expect(
        ServerPairing.parse(
          code({'server': 'https://example.com', 'token': ''}),
        ),
        isNull,
      );
    });

    test('allows http only on private networks', () {
      expect(normalizeServer('http://192.168.1.20:8080')?.port, 8080);
      expect(normalizeServer('http://100.101.1.2'), isNotNull);
      expect(
        normalizeServer('repfuel.example.com/admin').toString(),
        'https://repfuel.example.com',
      );
      expect(normalizeServer('http://8.8.8.8'), isNull);
    });
  });

  test(
    'snapshots the database as gzipped SQLite with its schema version',
    () async {
      final bytes = gzip.decode(await build().snapshot());
      expect(ascii.decode(bytes.sublist(0, 15)), 'SQLite format 3');
      final version = ByteData.sublistView(
        Uint8List.fromList(bytes),
        60,
        64,
      ).getUint32(0);
      expect(version, 11);
      expect(temp.listSync(), isEmpty);
    },
  );

  test('connect checks the token, saves it and uploads a snapshot', () async {
    final sync = build();
    final result = await sync.connect(
      ServerPairing(Uri.parse('https://repfuel.example.com'), 'secret'),
    );
    expect(result.ok, isTrue);
    expect(requests.map((r) => '${r.method} ${r.url.path}'), [
      'GET /api/status',
      'POST /api/snapshot',
    ]);
    expect(requests.last.headers['authorization'], 'Bearer secret');
    expect(
      gzip.decode(requests.last.bodyBytes).take(6),
      ascii.encode('SQLite'),
    );
    expect(await sync.server(), Uri.parse('https://repfuel.example.com'));
    expect(await sync.lastSync(), isNotNull);
  });

  test('a refused token is not saved', () async {
    status = 401;
    final sync = build();
    final result = await sync.connect(
      ServerPairing(Uri.parse('https://repfuel.example.com'), 'old'),
    );
    expect(result.outcome, SyncOutcome.unauthorized);
    expect(await sync.server(), isNull);
  });

  test('server rejections are kept as the last error', () async {
    final sync = build();
    await sync.connect(
      ServerPairing(Uri.parse('https://repfuel.example.com'), 't'),
    );
    status = 422;
    final result = await sync.syncNow();
    expect(result.describe(), 'Schema version 3 is too old.');
    expect(await sync.lastError(), 'Schema version 3 is too old.');
  });

  test(
    'automatic sync skips when nothing changed and respects the switch',
    () async {
      final sync = build();
      await sync.connect(
        ServerPairing(Uri.parse('https://repfuel.example.com'), 't'),
      );
      requests.clear();
      await sync.syncIfChanged();
      expect(requests, isEmpty);

      final db = await AppDatabase.instance.database;
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await db.insert('weights', {
        'day': '2026-12-21',
        'kg': 80.0,
        'logged_at': 1,
      });
      await sync.setAutoSync(false);
      await sync.syncIfChanged();
      expect(requests, isEmpty);
      await sync.setAutoSync(true);
      await sync.syncIfChanged();
      expect(requests.single.url.path, '/api/snapshot');
    },
  );

  test('disconnect forgets the server', () async {
    final sync = build();
    await sync.connect(
      ServerPairing(Uri.parse('https://repfuel.example.com'), 't'),
    );
    await sync.disconnect();
    expect(await sync.server(), isNull);
    expect(await sync.lastSync(), isNull);
  });

  test('describes the last sync time', () {
    final now = DateTime(2026, 12, 21, 12);
    expect(describeLastSync(null), 'Not synced yet');
    expect(
      describeLastSync(now.subtract(const Duration(minutes: 5)), now: now),
      'Synced 5 min ago',
    );
    expect(
      describeLastSync(now.subtract(const Duration(hours: 3)), now: now),
      'Synced 3 h ago',
    );
  });
}
