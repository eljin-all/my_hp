import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/backup/backup_cipher.dart';
import 'package:project_hp/core/database/app_database.dart';

class BackupService {
  BackupService(this._database);

  final AppDatabase _database;
  final BackupCipher _cipher = BackupCipher();

  static const String snapshotFormat = 'my_hp_backup';
  static const int snapshotVersion = 1;

  /// Собирает снимок всех локальных данных и возвращает зашифрованный
  /// E2E-конверт в виде байтов файла.
  Future<Uint8List> exportBytes(String passphrase) async {
    if (passphrase.length < 6) {
      throw const BackupException(
        'Пароль должен быть не короче 6 символов.',
      );
    }
    final snapshot = await _buildSnapshot();
    final envelopeJson = await _cipher.encryptJson(snapshot, passphrase);
    return Uint8List.fromList(utf8.encode(envelopeJson));
  }

  /// Расшифровывает файл и заменяет локальные данные содержимым бэкапа.
  Future<void> importBytes(Uint8List bytes, String passphrase) async {
    if (passphrase.isEmpty) {
      throw const BackupException('Пароль не может быть пустым.');
    }
    String text;
    try {
      text = utf8.decode(bytes);
    } catch (_) {
      throw const BackupException('Файл не является бэкапом My HP.');
    }
    final snapshot = await _cipher.decryptJson(text, passphrase);
    if (snapshot['format'] != snapshotFormat) {
      throw const BackupException('Файл не является бэкапом My HP.');
    }
    final version = (snapshot['version'] as num?)?.toInt();
    if (version != snapshotVersion) {
      throw const BackupException('Неподдерживаемая версия бэкапа.');
    }
    final dataRaw = snapshot['data'];
    if (dataRaw is! Map) {
      throw const BackupException('Повреждённый бэкап: нет данных.');
    }
    final data = Map<String, dynamic>.from(dataRaw);
    await _applySnapshot(data);
  }

  Future<Map<String, dynamic>> _buildSnapshot() async {
    final db = await _database.database;
    return db.transaction((txn) async {
      final profileRows = await txn.query(
        'profile',
        where: 'id = 1',
        limit: 1,
      );
      final settingsRows = await txn.query('settings');
      final settings = <String, String>{};
      for (final row in settingsRows) {
        final key = row['key'] as String?;
        if (key == null || key == 'legacy_migrated') continue;
        settings[key] = (row['value'] ?? '').toString();
      }

      Future<List<Map<String, dynamic>>> table(
        String name, {
        String? orderBy,
      }) async {
        final rows = await txn.query(name, orderBy: orderBy);
        return rows.map((row) => Map<String, dynamic>.from(row)).toList();
      }

      return {
        'format': snapshotFormat,
        'version': snapshotVersion,
        'created_at': DateTime.now().toIso8601String(),
        'data': {
          'profile': profileRows.isEmpty
              ? null
              : Map<String, dynamic>.from(profileRows.first),
          'settings': settings,
          'selected_diseases': await table(
            'selected_diseases',
            orderBy: 'sort_order ASC',
          ),
          'selected_traumas': await table(
            'selected_traumas',
            orderBy: 'sort_order ASC',
          ),
          'selected_activities': await table(
            'selected_activities',
            orderBy: 'sort_order ASC',
          ),
          'diary_entries': await table('diary_entries', orderBy: 'date DESC'),
          'hp_history': await table('hp_history', orderBy: 'time ASC, id ASC'),
          'ai_conversations': await table(
            'ai_conversations',
            orderBy: 'updated_at DESC',
          ),
          'ai_messages': await table(
            'ai_messages',
            orderBy: 'created_at ASC, rowid ASC',
          ),
          'reminders': await table('reminders', orderBy: 'id ASC'),
          'medications': await table('medications', orderBy: 'id ASC'),
          'medication_intakes': await table(
            'medication_intakes',
            orderBy: 'date ASC, minutes ASC, id ASC',
          ),
          'weekly_plan_items': await table(
            'weekly_plan_items',
            orderBy: 'week_start ASC, id ASC',
          ),
        },
      };
    });
  }

  Future<void> _applySnapshot(Map<String, dynamic> data) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete('weekly_plan_items');
      await txn.delete('medication_intakes');
      await txn.delete('medications');
      await txn.delete('reminders');
      await txn.delete('ai_messages');
      await txn.delete('ai_conversations');
      await txn.delete('hp_history');
      await txn.delete('diary_entries');
      await txn.delete('selected_activities');
      await txn.delete('selected_traumas');
      await txn.delete('selected_diseases');
      await txn.delete('settings');
      await txn.delete('profile');

      // Settings
      final settings = data['settings'];
      if (settings is Map) {
        for (final entry in settings.entries) {
          final key = entry.key.toString();
          if (key == 'legacy_migrated') continue;
          await txn.insert(
            'settings',
            {'key': key, 'value': entry.value.toString()},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      await txn.insert(
        'settings',
        {'key': 'legacy_migrated', 'value': '1'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      final profile = data['profile'];
      if (profile is Map) {
        final name = (profile['name'] ?? 'Друг').toString().trim();
        await txn.insert('profile', {
          'id': 1,
          'name': name.isEmpty ? 'Друг' : name,
          'age': ((profile['age'] as num?)?.toInt() ?? 30).clamp(1, 120),
          'height':
              ((profile['height'] as num?)?.toDouble() ?? 170).clamp(50, 300),
          'weight':
              ((profile['weight'] as num?)?.toDouble() ?? 65).clamp(10, 500),
          'gender': (profile['gender'] ?? 'male').toString() == 'female'
              ? 'female'
              : 'male',
          'avatar': profile['avatar']?.toString(),
        });
      }

      await _restoreSelections(txn, data);
      await _restoreDiary(txn, data['diary_entries']);
      await _restoreHpHistory(txn, data['hp_history']);
      await _restoreAi(txn, data);
      await _restoreReminders(txn, data['reminders']);
      await _restoreMedications(txn, data);
      await _restoreWeeklyPlan(txn, data['weekly_plan_items']);
    });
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
        await txn.insert(
          'selected_diseases',
          {
            'disease_id': id,
            'param': (item['param'] as num?)?.toDouble() ?? 1.0,
            'sort_order': (item['sort_order'] as num?)?.toInt() ?? 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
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
        await txn.insert(
          'selected_traumas',
          {
            'trauma_id': id,
            'param': (item['param'] as num?)?.toDouble() ?? 1.0,
            'sort_order': (item['sort_order'] as num?)?.toInt() ?? 0,
            'started_at':
                (startedAt == null || startedAt.isEmpty) ? null : startedAt,
            'duration_days':
                (duration != null && duration > 0) ? duration : null,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }

    final activities = data['selected_activities'];
    if (activities is List) {
      for (final item in activities.whereType<Map>()) {
        final id = (item['activity_id'] as num?)?.toInt();
        if (id == null || id <= 0) continue;
        await txn.insert(
          'selected_activities',
          {
            'activity_id': id,
            'param': (item['param'] as num?)?.toDouble() ?? 1.0,
            'sort_order': (item['sort_order'] as num?)?.toInt() ?? 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }
  }

  Future<void> _restoreDiary(Transaction txn, dynamic rows) async {
    if (rows is! List) return;
    var index = 0;
    for (final item in rows.whereType<Map>()) {
      final idRaw = (item['id'] ?? '').toString().trim();
      final id = idRaw.isEmpty
          ? '${DateTime.now().microsecondsSinceEpoch}_${index++}'
          : idRaw;
      await txn.insert(
        'diary_entries',
        {
          'id': id,
          'date': (item['date'] ?? DateTime.now().toIso8601String())
              .toString(),
          'mood': ((item['mood'] as num?)?.toInt() ?? 3).clamp(1, 5),
          'energy': ((item['energy'] as num?)?.toInt() ?? 3).clamp(1, 5),
          'sleep_hours':
              (item['sleep_hours'] as num?)?.toDouble() ?? 8.0,
          'note': (item['note'] ?? '').toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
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

  Future<void> _restoreReminders(Transaction txn, dynamic rows) async {
    if (rows is! List) return;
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
        'created_at':
            (item['created_at'] ?? DateTime.now().toIso8601String())
                .toString(),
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

  Future<void> _restoreMedications(
    Transaction txn,
    Map<String, dynamic> data,
  ) async {
    final courses = data['medications'];
    if (courses is List) {
      for (final item in courses.whereType<Map>()) {
        final name = (item['name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final start = _validDateKey(item['start_date']) ??
            _validDateKey(DateTime.now())!;
        var end = _validDateKey(item['end_date']);
        if (end != null && end.compareTo(start) < 0) end = start;
        final values = <String, Object?>{
          'name': name,
          'dosage': (item['dosage'] ?? '').toString(),
          'notes': (item['notes'] ?? '').toString(),
          'start_date': start,
          'end_date': end,
          'times': (item['times'] ?? '[540]').toString(),
          'remind': item['remind'] == false || item['remind'] == 0 ? 0 : 1,
          'created_at':
              (item['created_at'] ?? DateTime.now().toIso8601String())
                  .toString(),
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
      final courseIds = (await txn.query('medications', columns: ['id']))
          .map((row) => (row['id'] as num).toInt())
          .toSet();
      for (final item in intakes.whereType<Map>()) {
        final medicationId = (item['medication_id'] as num?)?.toInt();
        if (medicationId == null || !courseIds.contains(medicationId)) {
          continue;
        }
        final date = _validDateKey(item['date']);
        if (date == null) continue;
        final minutes =
            ((item['minutes'] as num?)?.toInt() ?? 0).clamp(0, 1439).toInt();
        await txn.insert(
          'medication_intakes',
          {
            'medication_id': medicationId,
            'date': date,
            'minutes': minutes,
            'taken_at':
                (item['taken_at'] ?? DateTime.now().toIso8601String())
                    .toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }
  }

  static String? _validDateKey(dynamic value) {
    final raw = value?.toString().trim();
    if (raw == null || raw.isEmpty) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    final year = parsed.year.toString().padLeft(4, '0');
    final month = parsed.month.toString().padLeft(2, '0');
    final day = parsed.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  Future<void> _restoreWeeklyPlan(Transaction txn, dynamic rows) async {
    if (rows is! List) return;
    for (final item in rows.whereType<Map>()) {
      final title = (item['title'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final weekStart = _validDateKey(item['week_start']);
      if (weekStart == null) continue;
      await txn.insert(
        'weekly_plan_items',
        {
          'week_start': weekStart,
          'title': title,
          'icon_key': (item['icon_key'] ?? 'check').toString(),
          'target_days':
              ((item['target_days'] as num?)?.toInt() ?? 3).clamp(1, 7).toInt(),
          'done_mask':
              ((item['done_mask'] as num?)?.toInt() ?? 0).clamp(0, 127).toInt(),
          'created_at':
              (item['created_at'] ?? DateTime.now().toIso8601String())
                  .toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<void> _restoreAi(
    Transaction txn,
    Map<String, dynamic> data,
  ) async {
    final conversations = data['ai_conversations'];
    if (conversations is List) {
      for (final item in conversations.whereType<Map>()) {
        final id = (item['id'] ?? '').toString();
        if (id.isEmpty) continue;
        final now = DateTime.now().toIso8601String();
        await txn.insert(
          'ai_conversations',
          {
            'id': id,
            'title': (item['title'] ?? 'Диалог').toString(),
            'created_at': (item['created_at'] ?? now).toString(),
            'updated_at': (item['updated_at'] ?? now).toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }

    final messages = data['ai_messages'];
    if (messages is List) {
      final conversationIds = (await txn.query(
        'ai_conversations',
        columns: ['id'],
      ))
          .map((row) => row['id'] as String)
          .toSet();
      for (final item in messages.whereType<Map>()) {
        final id = (item['id'] ?? '').toString();
        final conversationId = (item['conversation_id'] ?? '').toString();
        if (id.isEmpty ||
            conversationId.isEmpty ||
            !conversationIds.contains(conversationId)) {
          continue;
        }
        final role = item['role'] == 'user' ? 'user' : 'assistant';
        final status = switch (item['status']) {
          'sending' => 'sending',
          'error' => 'error',
          'cancelled' => 'cancelled',
          _ => 'sent',
        };
        final metaRaw = item['meta_json'];
        await txn.insert(
          'ai_messages',
          {
            'id': id,
            'conversation_id': conversationId,
            'role': role,
            'text': (item['text'] ?? '').toString(),
            'status': status,
            'meta_json': metaRaw?.toString(),
            'created_at': (item['created_at'] ?? DateTime.now().toIso8601String())
                .toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }
  }
}
