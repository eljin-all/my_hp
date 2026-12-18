import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/backup/backup_codec.dart';
import 'package:project_hp/core/time/clock.dart';

/// Профиль, настройки, выбранные записи, дневник и история HP.
class CoreBackupCodec extends BackupSectionCodec {
  CoreBackupCodec(this._clock);

  final Clock _clock;

  static const String _legacyMigratedKey = 'legacy_migrated';

  @override
  Future<Map<String, dynamic>> export(Transaction txn) async {
    final profileRows = await txn.query('profile', where: 'id = 1', limit: 1);
    final settingsRows = await txn.query('settings');
    final settings = <String, String>{};
    for (final row in settingsRows) {
      final key = row['key'] as String?;
      if (key == null || key == _legacyMigratedKey) continue;
      settings[key] = (row['value'] ?? '').toString();
    }
    return {
      'profile': profileRows.isEmpty
          ? null
          : Map<String, dynamic>.from(profileRows.first),
      'settings': settings,
      'selected_diseases': await BackupCodecUtils.table(
        txn,
        'selected_diseases',
        orderBy: 'sort_order ASC',
      ),
      'selected_traumas': await BackupCodecUtils.table(
        txn,
        'selected_traumas',
        orderBy: 'sort_order ASC',
      ),
      'selected_activities': await BackupCodecUtils.table(
        txn,
        'selected_activities',
        orderBy: 'sort_order ASC',
      ),
      'diary_entries': await BackupCodecUtils.table(
        txn,
        'diary_entries',
        orderBy: 'date DESC',
      ),
      'hp_history': await BackupCodecUtils.table(
        txn,
        'hp_history',
        orderBy: 'time ASC, id ASC',
      ),
    };
  }

  @override
  Future<void> clear(Transaction txn) async {
    await txn.delete('hp_history');
    await txn.delete('diary_entries');
    await txn.delete('selected_activities');
    await txn.delete('selected_traumas');
    await txn.delete('selected_diseases');
    await txn.delete('settings');
    await txn.delete('profile');
  }

  @override
  Future<void> restore(Transaction txn, Map<String, dynamic> data) async {
    final settings = data['settings'];
    if (settings is Map) {
      for (final entry in settings.entries) {
        final key = entry.key.toString();
        if (key == _legacyMigratedKey) continue;
        await txn.insert('settings', {
          'key': key,
          'value': entry.value.toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
    await txn.insert('settings', {
      'key': _legacyMigratedKey,
      'value': '1',
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    final profile = data['profile'];
    if (profile is Map) {
      final name = (profile['name'] ?? 'Друг').toString().trim();
      await txn.insert('profile', {
        'id': 1,
        'name': name.isEmpty ? 'Друг' : name,
        'age': ((profile['age'] as num?)?.toInt() ?? 30).clamp(1, 120),
        'height': ((profile['height'] as num?)?.toDouble() ?? 170).clamp(
          50,
          300,
        ),
        'weight': ((profile['weight'] as num?)?.toDouble() ?? 65).clamp(
          10,
          500,
        ),
        'gender': (profile['gender'] ?? 'male').toString() == 'female'
            ? 'female'
            : 'male',
        'avatar': profile['avatar']?.toString(),
      });
    }

    await _restoreSelections(txn, data);
    await _restoreDiary(txn, data['diary_entries']);
    await _restoreHpHistory(txn, data['hp_history']);
  }

  Future<void> _restoreSelections(
    Transaction txn,
    Map<String, dynamic> data,
  ) async {
    final diseases = data['selected_diseases'];
    if (diseases is List) {
      for (final item in diseases.whereType<Map>()) {
        final id = (item['disease_id'] ?? '').toString();
        if (id.isEmpty) continue;
        await txn.insert('selected_diseases', {
          'disease_id': id,
          'param': (item['param'] as num?)?.toDouble() ?? 1.0,
          'sort_order': (item['sort_order'] as num?)?.toInt() ?? 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }

    final traumas = data['selected_traumas'];
    if (traumas is List) {
      for (final item in traumas.whereType<Map>()) {
        final id = (item['trauma_id'] as num?)?.toInt();
        if (id == null || id <= 0) continue;
        final startedRaw = item['started_at'];
        final startedAt = startedRaw?.toString();
        final duration = (item['duration_days'] as num?)?.toInt();
        await txn.insert('selected_traumas', {
          'trauma_id': id,
          'param': (item['param'] as num?)?.toDouble() ?? 1.0,
          'sort_order': (item['sort_order'] as num?)?.toInt() ?? 0,
          'started_at': (startedAt == null || startedAt.isEmpty)
              ? null
              : startedAt,
          'duration_days': (duration != null && duration > 0) ? duration : null,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }

    final activities = data['selected_activities'];
    if (activities is List) {
      for (final item in activities.whereType<Map>()) {
        final id = (item['activity_id'] as num?)?.toInt();
        if (id == null || id <= 0) continue;
        await txn.insert('selected_activities', {
          'activity_id': id,
          'param': (item['param'] as num?)?.toDouble() ?? 1.0,
          'sort_order': (item['sort_order'] as num?)?.toInt() ?? 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
  }

  Future<void> _restoreDiary(Transaction txn, dynamic rows) async {
    if (rows is! List) return;
    final now = _clock.now();
    var index = 0;
    for (final item in rows.whereType<Map>()) {
      final idRaw = (item['id'] ?? '').toString().trim();
      final id = idRaw.isEmpty
          ? '${_clock.now().microsecondsSinceEpoch}_${index++}'
          : idRaw;
      await txn.insert('diary_entries', {
        'id': id,
        'date': (item['date'] ?? now.toIso8601String()).toString(),
        'mood': ((item['mood'] as num?)?.toInt() ?? 3).clamp(1, 5),
        'energy': ((item['energy'] as num?)?.toInt() ?? 3).clamp(1, 5),
        'sleep_hours': (item['sleep_hours'] as num?)?.toDouble() ?? 8.0,
        'note': (item['note'] ?? '').toString(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> _restoreHpHistory(Transaction txn, dynamic rows) async {
    if (rows is! List) return;
    for (final item in rows.whereType<Map>()) {
      final hp = (item['hp'] as num?)?.toInt();
      final time = item['time']?.toString();
      if (hp == null || time == null || time.isEmpty) continue;
      await txn.insert('hp_history', {'hp': hp, 'time': time});
    }
  }
}
