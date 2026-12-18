import 'package:sqflite/sqflite.dart';

/// Секция бэкапа: сама экспортирует свои таблицы, очищает и восстанавливает их.
abstract class BackupSectionCodec {
  Future<Map<String, dynamic>> export(Transaction txn);

  Future<void> clear(Transaction txn);

  Future<void> restore(Transaction txn, Map<String, dynamic> data);
}

class BackupCodecUtils {
  const BackupCodecUtils._();

  static Future<List<Map<String, dynamic>>> table(
    Transaction txn,
    String name, {
    String? orderBy,
  }) async {
    final rows = await txn.query(name, orderBy: orderBy);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  static String? validDateKey(dynamic value) {
    final raw = value?.toString().trim();
    if (raw == null || raw.isEmpty) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    final year = parsed.year.toString().padLeft(4, '0');
    final month = parsed.month.toString().padLeft(2, '0');
    final day = parsed.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
