import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

/// Локальная база пользовательских данных (SQLite).
///
/// Хранит профиль, выбранные записи, дневник, историю HP, настройки,
/// экстренную помощь и историю AI-чатов. При первом запуске после
/// обновления автоматически переносит данные из старых SharedPreferences.
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  /// Для тестов можно задать inMemoryDatabasePath.
  static String? overridePath;

  Database? _db;
  Future<Database>? _opening;

  Future<Database> get database {
    final existing = _db;
    if (existing != null) return Future.value(existing);
    return _opening ??= _open().whenComplete(() => _opening = null);
  }

  Future<Database> _open() async {
    final path = overridePath ?? p.join(await getDatabasesPath(), 'my_hp.db');
    final db = await openDatabase(
      path,
      version: 4,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: _onOpen,
    );
    _db = db;
    return db;
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null) await db.close();
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE profile (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        name TEXT NOT NULL,
        age INTEGER NOT NULL,
        height REAL NOT NULL,
        weight REAL NOT NULL,
        gender TEXT NOT NULL,
        avatar TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE selected_diseases (
        disease_id TEXT PRIMARY KEY,
        param REAL NOT NULL,
        sort_order INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE selected_traumas (
        trauma_id INTEGER PRIMARY KEY,
        param REAL NOT NULL,
        sort_order INTEGER NOT NULL,
        started_at TEXT,
        duration_days INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE selected_activities (
        activity_id INTEGER PRIMARY KEY,
        param REAL NOT NULL,
        sort_order INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE diary_entries (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        mood INTEGER NOT NULL,
        energy INTEGER NOT NULL,
        sleep_hours REAL NOT NULL,
        note TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE hp_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        hp INTEGER NOT NULL,
        time TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE ai_conversations (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE ai_messages (
        id TEXT PRIMARY KEY,
        conversation_id TEXT NOT NULL,
        role TEXT NOT NULL,
        text TEXT NOT NULL,
        status TEXT NOT NULL,
        meta_json TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await _createRemindersTable(db);
    await _createMedicationTables(db);
    await _createWeeklyPlanTables(db);
    await _createCoreIndexes(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        'ALTER TABLE selected_traumas ADD COLUMN started_at TEXT',
      );
      await db.execute(
        'ALTER TABLE selected_traumas ADD COLUMN duration_days INTEGER',
      );
      await _createRemindersTable(db);
    }
    if (oldVersion < 3) {
      await _createMedicationTables(db);
    }
    if (oldVersion < 4) {
      await _createWeeklyPlanTables(db);
    }
    await _createCoreIndexes(db);
  }

  Future<void> _createRemindersTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reminders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        minutes INTEGER NOT NULL,
        weekdays INTEGER NOT NULL,
        enabled INTEGER NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createCoreIndexes(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final tables = rows.map((row) => row['name']?.toString()).toSet();
    if (tables.contains('ai_messages')) {
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_ai_messages_conversation '
        'ON ai_messages(conversation_id, created_at)',
      );
    }
    if (tables.contains('hp_history')) {
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_hp_history_time ON hp_history(time)',
      );
    }
    if (tables.contains('diary_entries')) {
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_diary_date ON diary_entries(date)',
      );
    }
  }

  Future<void> _createWeeklyPlanTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS weekly_plan_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        week_start TEXT NOT NULL,
        title TEXT NOT NULL,
        icon_key TEXT NOT NULL,
        target_days INTEGER NOT NULL,
        done_mask INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        UNIQUE(week_start, title)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_weekly_plan_week '
      'ON weekly_plan_items(week_start)',
    );
  }

  Future<void> _createMedicationTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS medications (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        dosage TEXT NOT NULL,
        notes TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT,
        times TEXT NOT NULL,
        remind INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS medication_intakes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        medication_id INTEGER NOT NULL,
        date TEXT NOT NULL,
        minutes INTEGER NOT NULL,
        taken_at TEXT NOT NULL,
        UNIQUE(medication_id, date, minutes)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_medication_intakes_date '
      'ON medication_intakes(date)',
    );
  }

  Future<void> _onOpen(Database db) async {
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['legacy_migrated'],
      limit: 1,
    );
    if (rows.isNotEmpty && rows.first['value'] == '1') return;
    final migrated = await _migrateFromSharedPreferences(db);
    if (!migrated) return;
    await db.insert(
      'settings',
      {'key': 'legacy_migrated', 'value': '1'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---------- settings helpers ----------

  Future<String?> getSetting(String key) async {
    final db = await database;
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert(
      'settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> removeSetting(String key) async {
    final db = await database;
    await db.delete('settings', where: 'key = ?', whereArgs: [key]);
  }

  // ---------- legacy migration ----------

  Future<bool> _migrateFromSharedPreferences(Database db) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hasLegacyData = [
        'user_profile',
        'user_avatar',
        'theme_mode',
        'user_diseases',
        'user_traumas',
        'user_activities',
        'hp_history',
        'diary_entries',
        'revive_bonus',
        'call_ambulance',
        'ambulance_phone',
        'critical_threshold',
        'age',
        'height',
        'weight',
        'gender',
      ].any((key) => prefs.containsKey(key));
      if (!hasLegacyData) return true;

      await db.transaction((txn) async {
        // Profile
        final rawProfile = _asString(prefs.get('user_profile'));
        Map<String, dynamic>? profile;
        if (rawProfile != null && rawProfile.trim().isNotEmpty) {
          try {
            final decoded = jsonDecode(rawProfile);
            if (decoded is Map) {
              profile = Map<String, dynamic>.from(decoded);
            }
          } catch (_) {}
        }
        if (profile == null) {
          final age = _asInt(prefs.get('age'));
          final height = _asDouble(prefs.get('height'));
          final weight = _asDouble(prefs.get('weight'));
          if (age != null && height != null && weight != null) {
            profile = {
              'name': 'Друг',
              'age': age,
              'height': height,
              'weight': weight,
              'gender': _asString(prefs.get('gender')) ?? 'male',
            };
          }
        }
        if (profile != null) {
          final name = _asString(profile['name'])?.trim();
          final avatar = _asString(prefs.get('user_avatar'));
          await txn.insert(
            'profile',
            {
              'id': 1,
              'name': (name == null || name.isEmpty) ? 'Друг' : name,
              'age': (_asInt(profile['age']) ?? 30).clamp(1, 120),
              'height': (_asDouble(profile['height']) ?? 170).clamp(50, 300),
              'weight': (_asDouble(profile['weight']) ?? 65).clamp(10, 500),
              'gender': _asString(profile['gender']) == 'female'
                  ? 'female'
                  : 'male',
              'avatar': (avatar == null || avatar.isEmpty) ? null : avatar,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        Future<void> putSetting(String key, String? value) async {
          if (value == null) return;
          await txn.insert(
            'settings',
            {'key': key, 'value': value},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        await putSetting('theme_mode', _asString(prefs.get('theme_mode')));
        await putSetting('revive_bonus', _asString(prefs.get('revive_bonus')));
        final emergencyEnabled = _asBool(prefs.get('call_ambulance'));
        if (emergencyEnabled != null) {
          await putSetting('call_ambulance', emergencyEnabled ? '1' : '0');
        }
        await putSetting(
          'ambulance_phone',
          _asString(prefs.get('ambulance_phone')),
        );
        final threshold = _asInt(prefs.get('critical_threshold'));
        if (threshold != null) {
          await putSetting('critical_threshold', threshold.toString());
        }

        // Selections
        final diseaseParams = _decodeMap(prefs.get('disease_params'));
        final diseaseIds = _asStringList(prefs.get('user_diseases'));
        for (var i = 0; i < diseaseIds.length; i++) {
          final id = diseaseIds[i];
          await txn.insert(
            'selected_diseases',
            {
              'disease_id': id,
              'param': _asDouble(diseaseParams[id]) ?? 1.0,
              'sort_order': i,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        final traumaParams = _decodeMap(prefs.get('trauma_params'));
        final traumaIds = _asStringList(prefs.get('user_traumas'));
        for (var i = 0; i < traumaIds.length; i++) {
          final id = int.tryParse(traumaIds[i]);
          if (id == null || id <= 0) continue;
          await txn.insert(
            'selected_traumas',
            {
              'trauma_id': id,
              'param': _asDouble(traumaParams[traumaIds[i]]) ?? 1.0,
              'sort_order': i,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        final activityParams = _decodeMap(prefs.get('activity_params'));
        final activityIds = _asStringList(prefs.get('user_activities'));
        for (var i = 0; i < activityIds.length; i++) {
          final id = int.tryParse(activityIds[i]);
          if (id == null || id <= 0) continue;
          await txn.insert(
            'selected_activities',
            {
              'activity_id': id,
              'param': _asDouble(activityParams[activityIds[i]]) ?? 1.0,
              'sort_order': i,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        // Diary
        final rawDiary = _asString(prefs.get('diary_entries'));
        if (rawDiary != null) {
          try {
            final list = jsonDecode(rawDiary);
            if (list is List) {
              for (final item in list.whereType<Map>()) {
                try {
                  final map = Map<String, dynamic>.from(item);
                  final idRaw = _asString(map['id'])?.trim();
                  final id = (idRaw == null || idRaw.isEmpty)
                      ? DateTime.now().microsecondsSinceEpoch.toString()
                      : idRaw;
                  final date = _asString(map['date']);
                  await txn.insert(
                    'diary_entries',
                    {
                      'id': id,
                      'date': (date == null || date.isEmpty)
                          ? DateTime.now().toIso8601String()
                          : date,
                      'mood': (_asInt(map['mood']) ?? 3).clamp(1, 5),
                      'energy': (_asInt(map['energy']) ?? 3).clamp(1, 5),
                      'sleep_hours': _asDouble(map['sleepHours']) ?? 8.0,
                      'note': _asString(map['note']) ?? '',
                    },
                    conflictAlgorithm: ConflictAlgorithm.replace,
                  );
                } catch (_) {
                  // Пропускаем только повреждённую запись.
                }
              }
            }
          } catch (_) {}
        }

        // HP history
        final rawHistory = _asString(prefs.get('hp_history'));
        if (rawHistory != null) {
          try {
            final list = jsonDecode(rawHistory);
            if (list is List) {
              for (final item in list.whereType<Map>()) {
                try {
                  final map = Map<String, dynamic>.from(item);
                  final hp = _asInt(map['hp']);
                  final time = _asString(map['time']);
                  if (hp == null || time == null || time.isEmpty) continue;
                  await txn.insert('hp_history', {'hp': hp, 'time': time});
                } catch (_) {
                  // Пропускаем только повреждённую запись.
                }
              }
            }
          } catch (_) {}
        }
      });
      return true;
    } catch (_) {
      // Не даём проблемам миграции блокировать запуск приложения;
      // попробуем перенести данные при следующем открытии БД.
      return false;
    }
  }

  static Map<String, dynamic> _decodeMap(dynamic raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is! String || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return const {};
  }

  static String? _asString(dynamic value) {
    if (value == null) return null;
    return value.toString();
  }

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString().trim() ?? '');
  }

  static double? _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    final parsed = double.tryParse(value?.toString().trim() ?? '');
    if (parsed != null) return parsed;
    return _asInt(value)?.toDouble();
  }

  static bool? _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final normalized = value?.toString().trim().toLowerCase();
    if (normalized == 'true' || normalized == '1') return true;
    if (normalized == 'false' || normalized == '0') return false;
    return null;
  }

  static List<String> _asStringList(dynamic value) {
    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }
    return const [];
  }
}
