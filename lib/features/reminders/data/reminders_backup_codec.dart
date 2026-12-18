import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/backup/backup_codec.dart';
import 'package:project_hp/core/time/clock.dart';

class RemindersBackupCodec extends BackupSectionCodec {
  RemindersBackupCodec(this._clock);

  final Clock _clock;

  @override
  Future<Map<String, dynamic>> export(Transaction txn) async {
    return {
      'reminders': await BackupCodecUtils.table(
        txn,
        'reminders',
        orderBy: 'id ASC',
      ),
    };
  }

  @override
  Future<void> clear(Transaction txn) async {
    await txn.delete('reminders');
  }

  @override
  Future<void> restore(Transaction txn, Map<String, dynamic> data) async {
    final rows = data['reminders'];
    if (rows is! List) return;
    final now = _clock.now().toIso8601String();
    for (final item in rows.whereType<Map>()) {
      final title = (item['title'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final values = <String, Object?>{
        'title': title,
        'minutes': ((item['minutes'] as num?)?.toInt() ?? 9 * 60)
            .clamp(0, 1439)
            .toInt(),
        'weekdays': ((item['weekdays'] as num?)?.toInt() ?? 0x7F)
            .clamp(1, 0x7F)
            .toInt(),
        'enabled': item['enabled'] == true || item['enabled'] == 1 ? 1 : 0,
        'created_at': (item['created_at'] ?? now).toString(),
      };
      final id = (item['id'] as num?)?.toInt();
      if (id != null && id > 0) values['id'] = id;
      await txn.insert(
        'reminders',
        values,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }
}
