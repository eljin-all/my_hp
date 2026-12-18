import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/backup/backup_codec.dart';
import 'package:project_hp/core/time/clock.dart';

class MedicationsBackupCodec extends BackupSectionCodec {
  MedicationsBackupCodec(this._clock);

  final Clock _clock;

  @override
  Future<Map<String, dynamic>> export(Transaction txn) async {
    return {
      'medications': await BackupCodecUtils.table(
        txn,
        'medications',
        orderBy: 'id ASC',
      ),
      'medication_intakes': await BackupCodecUtils.table(
        txn,
        'medication_intakes',
        orderBy: 'date ASC, minutes ASC, id ASC',
      ),
    };
  }

  @override
  Future<void> clear(Transaction txn) async {
    await txn.delete('medication_intakes');
    await txn.delete('medications');
  }

  @override
  Future<void> restore(Transaction txn, Map<String, dynamic> data) async {
    final now = _clock.now().toIso8601String();
    final courses = data['medications'];
    if (courses is List) {
      for (final item in courses.whereType<Map>()) {
        final name = (item['name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final start =
            BackupCodecUtils.validDateKey(item['start_date']) ??
            BackupCodecUtils.validDateKey(_clock.now())!;
        var end = BackupCodecUtils.validDateKey(item['end_date']);
        if (end != null && end.compareTo(start) < 0) end = start;
        final values = <String, Object?>{
          'name': name,
          'dosage': (item['dosage'] ?? '').toString(),
          'notes': (item['notes'] ?? '').toString(),
          'start_date': start,
          'end_date': end,
          'times': (item['times'] ?? '[540]').toString(),
          'remind': item['remind'] == false || item['remind'] == 0 ? 0 : 1,
          'created_at': (item['created_at'] ?? now).toString(),
        };
        final id = (item['id'] as num?)?.toInt();
        if (id != null && id > 0) values['id'] = id;
        await txn.insert(
          'medications',
          values,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }
    final intakes = data['medication_intakes'];
    if (intakes is List) {
      final courseIds = (await txn.query(
        'medications',
        columns: ['id'],
      )).map((row) => (row['id'] as num).toInt()).toSet();
      for (final item in intakes.whereType<Map>()) {
        final medicationId = (item['medication_id'] as num?)?.toInt();
        if (medicationId == null || !courseIds.contains(medicationId)) {
          continue;
        }
        final date = BackupCodecUtils.validDateKey(item['date']);
        if (date == null) continue;
        final minutes = ((item['minutes'] as num?)?.toInt() ?? 0)
            .clamp(0, 1439)
            .toInt();
        await txn.insert('medication_intakes', {
          'medication_id': medicationId,
          'date': date,
          'minutes': minutes,
          'taken_at': (item['taken_at'] ?? now).toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
  }
}
