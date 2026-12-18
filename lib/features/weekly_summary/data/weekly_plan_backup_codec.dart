import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/backup/backup_codec.dart';
import 'package:project_hp/core/time/clock.dart';

class WeeklyPlanBackupCodec extends BackupSectionCodec {
  WeeklyPlanBackupCodec(this._clock);

  final Clock _clock;

  @override
  Future<Map<String, dynamic>> export(Transaction txn) async {
    return {
      'weekly_plan_items': await BackupCodecUtils.table(
        txn,
        'weekly_plan_items',
        orderBy: 'week_start ASC, id ASC',
      ),
    };
  }

  @override
  Future<void> clear(Transaction txn) async {
    await txn.delete('weekly_plan_items');
  }

  @override
  Future<void> restore(Transaction txn, Map<String, dynamic> data) async {
    final rows = data['weekly_plan_items'];
    if (rows is! List) return;
    final now = _clock.now().toIso8601String();
    for (final item in rows.whereType<Map>()) {
      final title = (item['title'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final weekStart = BackupCodecUtils.validDateKey(item['week_start']);
      if (weekStart == null) continue;
      await txn.insert('weekly_plan_items', {
        'week_start': weekStart,
        'title': title,
        'icon_key': (item['icon_key'] ?? 'check').toString(),
        'target_days': ((item['target_days'] as num?)?.toInt() ?? 3)
            .clamp(1, 7)
            .toInt(),
        'done_mask': ((item['done_mask'] as num?)?.toInt() ?? 0)
            .clamp(0, 127)
            .toInt(),
        'created_at': (item['created_at'] ?? now).toString(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }
}
