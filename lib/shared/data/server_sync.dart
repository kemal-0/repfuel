import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const pairingPrefix = 'repfuel-pair:';

class ServerPairing {
  const ServerPairing(this.server, this.token);

  final Uri server;
  final String token;

  static ServerPairing? parse(String text) {
    var value = text.trim();
    if (value.startsWith(pairingPrefix)) {
      try {
        value = utf8.decode(
          base64Url.decode(
            base64Url.normalize(value.substring(pairingPrefix.length)),
          ),
        );
      } catch (_) {
        return null;
      }
    }
    try {
      final json = jsonDecode(value);
      if (json is! Map) return null;
      final server = normalizeServer('${json['server'] ?? ''}');
      final token = '${json['token'] ?? ''}'.trim();
      if (server == null || token.isEmpty) return null;
      return ServerPairing(server, token);
    } catch (_) {
      return null;
    }
  }
}

Uri? normalizeServer(String text) {
  var value = text.trim();
  if (value.isEmpty) return null;
  if (!value.contains('://')) value = 'https://$value';
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.scheme != 'https' &&
      !(uri.scheme == 'http' && isPrivateHost(uri.host))) {
    return null;
  }
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
  );
}

bool isPrivateHost(String host) {
  if (host == 'localhost' || host.endsWith('.local')) return true;
  final parts = host.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.contains(null)) return false;
  final a = parts[0]!;
  final b = parts[1]!;
  return a == 10 ||
      a == 127 ||
      (a == 192 && b == 168) ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 100 && b >= 64 && b <= 127);
}

enum SyncOutcome { ok, unauthorized, rejected, unreachable, failed }

class SyncResult {
  const SyncResult(this.outcome, [this.message]);

  final SyncOutcome outcome;
  final String? message;

  bool get ok => outcome == SyncOutcome.ok;

  String describe() => switch (outcome) {
    SyncOutcome.ok => 'Synced',
    SyncOutcome.unauthorized => 'The server refused the pairing code. Create a new one on the admin page.',
    SyncOutcome.rejected => message ?? 'The server rejected the data.',
    SyncOutcome.unreachable => "Couldn't reach the server.",
    SyncOutcome.failed => message ?? 'Sync failed.',
  };
}

class ServerSync {
  ServerSync({
    http.Client Function()? client,
    Future<Directory> Function()? tempDir,
  }) : _client = client ?? http.Client.new,
       _tempDir = tempDir ?? getTemporaryDirectory;

  static final ServerSync instance = ServerSync();

  static const _kServer = 'server_url';
  static const _kAuto = 'server_auto_sync';
  static const _kLastSync = 'server_last_sync';
  static const _kLastError = 'server_last_error';
  static const _kToken = 'server_token';
  static const _secure = FlutterSecureStorage();
  static const _statusTimeout = Duration(seconds: 20);
  static const _uploadTimeout = Duration(seconds: 90);

  final http.Client Function() _client;
  final Future<Directory> Function() _tempDir;
  final ValueNotifier<int> revision = ValueNotifier(0);

  Future<SyncResult>? _running;

  void _bump() => revision.value++;

  Future<Uri?> server() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_kServer);
    return value == null ? null : Uri.tryParse(value);
  }

  Future<bool> autoSync() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kAuto) ?? true;
  }

  Future<void> setAutoSync(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAuto, value);
    _bump();
  }

  Future<DateTime?> lastSync() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getInt(_kLastSync);
    return value == null ? null : DateTime.fromMillisecondsSinceEpoch(value);
  }

  Future<String?> lastError() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kLastError);
  }

  Future<SyncResult> connect(ServerPairing pairing) async {
    final result = await _status(pairing.server, pairing.token);
    if (!result.ok) return result;
    final prefs = await SharedPreferences.getInstance();
    await _secure.write(key: _kToken, value: pairing.token);
    await prefs.setString(_kServer, pairing.server.toString());
    await prefs.remove(_kLastSync);
    await prefs.remove(_kLastError);
    _bump();
    return syncNow();
  }

  Future<void> disconnect() async {
    final prefs = await SharedPreferences.getInstance();
    await _secure.delete(key: _kToken);
    for (final key in const [_kServer, _kLastSync, _kLastError]) {
      await prefs.remove(key);
    }
    _bump();
  }

  Future<SyncResult> syncNow() =>
      _running ??= _sync().whenComplete(() => _running = null);

  Future<void> syncIfChanged() async {
    if (_running != null || !await autoSync()) return;
    final server = await this.server();
    if (server == null) return;
    final last = await lastSync();
    final db = await AppDatabase.instance.database;
    final file = File(db.path);
    if (last != null && await file.exists()) {
      final modified = await file.lastModified();
      final wal = File('${db.path}-wal');
      final walModified = await wal.exists()
          ? await wal.lastModified()
          : modified;
      final latest = walModified.isAfter(modified) ? walModified : modified;
      if (!latest.isAfter(last)) return;
    }
    await syncNow();
  }

  Future<SyncResult> _sync() async {
    final server = await this.server();
    final token = await _secure.read(key: _kToken);
    if (server == null || token == null) {
      return const SyncResult(SyncOutcome.failed, 'Not connected to a server.');
    }
    SyncResult result;
    try {
      final body = await snapshot();
      final client = _client();
      try {
        final response = await client
            .post(
              server.resolve('/api/snapshot'),
              headers: {
                'authorization': 'Bearer $token',
                'content-type': 'application/octet-stream',
              },
              body: body,
            )
            .timeout(_uploadTimeout);
        result = _interpret(response);
      } finally {
        client.close();
      }
    } on SocketException {
      result = const SyncResult(SyncOutcome.unreachable);
    } on TimeoutException {
      result = const SyncResult(SyncOutcome.unreachable);
    } on http.ClientException {
      result = const SyncResult(SyncOutcome.unreachable);
    } catch (error) {
      result = SyncResult(SyncOutcome.failed, 'Sync failed: $error');
    }
    final prefs = await SharedPreferences.getInstance();
    if (result.ok) {
      await prefs.setInt(_kLastSync, DateTime.now().millisecondsSinceEpoch);
      await prefs.remove(_kLastError);
    } else {
      await prefs.setString(_kLastError, result.describe());
    }
    _bump();
    return result;
  }

  Future<SyncResult> _status(Uri server, String token) async {
    final client = _client();
    try {
      final response = await client
          .get(
            server.resolve('/api/status'),
            headers: {'authorization': 'Bearer $token'},
          )
          .timeout(_statusTimeout);
      return _interpret(response);
    } on SocketException {
      return const SyncResult(SyncOutcome.unreachable);
    } on TimeoutException {
      return const SyncResult(SyncOutcome.unreachable);
    } on http.ClientException {
      return const SyncResult(SyncOutcome.unreachable);
    } finally {
      client.close();
    }
  }

  SyncResult _interpret(http.Response response) {
    if (response.statusCode == 200) return const SyncResult(SyncOutcome.ok);
    if (response.statusCode == 401) {
      return const SyncResult(SyncOutcome.unauthorized);
    }
    String? message;
    try {
      final json = jsonDecode(response.body);
      if (json is Map && json['message'] is String) {
        message = json['message'] as String;
      }
    } catch (_) {}
    if (response.statusCode == 413 || response.statusCode == 422) {
      return SyncResult(SyncOutcome.rejected, message);
    }
    return SyncResult(
      SyncOutcome.failed,
      message ?? 'The server answered with error ${response.statusCode}.',
    );
  }

  @visibleForTesting
  Future<Uint8List> snapshot() async {
    final db = await AppDatabase.instance.database;
    final dir = await _tempDir();
    final file = File(p.join(dir.path, 'repfuel-sync.db'));
    if (await file.exists()) await file.delete();
    try {
      await db.execute('VACUUM INTO ?', [file.path]);
    } on Exception {
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      await db.transaction((txn) async {
        await File(db.path).copy(file.path);
      });
    }
    try {
      return Uint8List.fromList(gzip.encode(await file.readAsBytes()));
    } finally {
      await file.delete();
    }
  }
}
