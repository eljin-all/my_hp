import 'dart:convert';

import 'package:project_hp/core/data/settings_repository.dart';
import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';

class HpRepository {
  HpRepository(this._database, this._settings);

  final AppDatabase _database;
  final SettingsRepository _settings;

  static const _keyReviveBonus = 'revive_bonus';

  Future<void> addRecord(int hp) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final last = await txn.query(
        'hp_history',
        columns: ['hp'],
        orderBy: 'id DESC',
        limit: 1,
      );
      if (last.isNotEmpty && (last.first['hp'] as num?)?.toInt() == hp) {
        return;
      }
      await txn.insert('hp_history', {
        'hp': hp,
        'time': DateTime.now().toIso8601String(),
      });
      final countRows = await txn.rawQuery(
        'SELECT COUNT(*) AS cnt FROM hp_history',
      );
      final count = (countRows.first['cnt'] as num?)?.toInt() ?? 0;
      if (count > 1000) {
        await txn.rawDelete(
          'DELETE FROM hp_history WHERE id IN '
          '(SELECT id FROM hp_history ORDER BY id ASC LIMIT ?)',
          [count - 1000],
        );
      }
    });
  }

  Future<List<HpRecord>> getHistory() async {
    final db = await _database.database;
    final rows = await db.query('hp_history', orderBy: 'time ASC, id ASC');
    return rows.map(HpRecord.fromDb).toList();
  }

  Future<void> clearHistory() async {
    final db = await _database.database;
    await db.delete('hp_history');
  }

  Future<void> saveReviveBonus(int bonus, {Duration? duration}) async {
    final until = DateTime.now().add(duration ?? const Duration(hours: 24));
    await _settings.setString(
      _keyReviveBonus,
      jsonEncode({'bonus': bonus, 'until': until.toIso8601String()}),
    );
  }

  Future<int> getReviveBonus() async {
    final raw = await _settings.getString(_keyReviveBonus);
    if (raw == null) return 0;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final until = DateTime.tryParse(data['until'] as String? ?? '');
      if (until == null || until.isBefore(DateTime.now())) {
        await _settings.remove(_keyReviveBonus);
        return 0;
      }
      return (data['bonus'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> clearReviveBonus() => _settings.remove(_keyReviveBonus);
}
