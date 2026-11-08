import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class FoodImages {
  FoodImages._();

  static Directory? _directory;

  static Future<Directory> directory() async {
    final existing = _directory;
    if (existing != null) return existing;
    final base = await getApplicationDocumentsDirectory();
    final created = await Directory(
      p.join(base.path, 'food_images'),
    ).create(recursive: true);
    return _directory = created;
  }

  static Future<void> init() async {
    await directory();
  }

  static File? file(String? name) {
    final directory = _directory;
    if (name == null || directory == null) return null;
    return File(p.join(directory.path, name));
  }

  static Future<String> save(List<int> bytes) async {
    final directory = await FoodImages.directory();
    final name = '${DateTime.now().microsecondsSinceEpoch}.jpg';
    await File(p.join(directory.path, name)).writeAsBytes(bytes);
    return name;
  }

  static Future<void> delete(String? name) async {
    final target = file(name);
    if (target != null && await target.exists()) await target.delete();
  }
}
