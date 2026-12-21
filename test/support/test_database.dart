import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> useTestDatabase() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  final dir = await Directory.systemTemp.createTemp('repfuel-test-');
  await databaseFactory.setDatabasesPath(dir.path);
}
