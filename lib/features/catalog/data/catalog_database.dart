import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Предсобранная read-only база МКБ-10 и справочников.
/// Копируется из ассетов при первом открытии и обновляется, если версия
/// ассета (meta.version) отличается от версии уже лежащего файла.
class CatalogDatabase {
  CatalogDatabase._();

  static final CatalogDatabase instance = CatalogDatabase._();

  /// Должна совпадать с `meta.version` в `assets/databases/catalog.db`.
  static const int catalogVersion = 3;

  /// Для тестов можно задать путь к временному файлу.
  static String? overridePath;

  Database? _db;
  Future<Database>? _opening;

  Future<Database> get database {
    final existing = _db;
    if (existing != null) return Future.value(existing);
    return _opening ??= _open().whenComplete(() => _opening = null);
  }

  Future<Database> _open() async {
    final path = overridePath ?? p.join(await getDatabasesPath(), 'catalog.db');
    if (await databaseExists(path)) {
      try {
        final existing = await openDatabase(path, readOnly: true);
        final rows = await existing.query(
          'meta',
          columns: ['value'],
          where: 'key = ?',
          whereArgs: ['version'],
          limit: 1,
        );
        final version = rows.isEmpty
            ? null
            : int.tryParse(rows.first['value'].toString());
        if (version == catalogVersion) {
          _db = existing;
          return existing;
        }
        await existing.close();
      } catch (_) {
        // Повреждённый/несовместимый файл будет перезаписан из ассета.
      }
      try {
        await File(path).delete();
      } catch (_) {}
    }

    final data = await rootBundle.load('assets/databases/catalog.db');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    await Directory(p.dirname(path)).create(recursive: true);
    await File(path).writeAsBytes(bytes, flush: true);
    final db = await openDatabase(path, readOnly: true);
    _db = db;
    return db;
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null) await db.close();
  }
}
