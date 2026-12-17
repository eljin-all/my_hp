import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';

class DiaryRepository {
  DiaryRepository(this._database);

  final AppDatabase _database;

  Future<List<DiaryEntry>> load() async {
    final db = await _database.database;
    final rows = await db.query(
      'diary_entries',
      orderBy: 'date DESC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<void> add(DiaryEntry entry) async {
    final db = await _database.database;
    await db.insert(
      'diary_entries',
      {
        'id': entry.id,
        'date': entry.date.toIso8601String(),
        'mood': entry.mood,
        'energy': entry.energy,
        'sleep_hours': entry.sleepHours,
        'note': entry.note,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> delete(String id) async {
    final db = await _database.database;
    await db.delete('diary_entries', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clear() async {
    final db = await _database.database;
    await db.delete('diary_entries');
  }

  DiaryEntry _fromRow(Map<String, Object?> row) {
    return DiaryEntry(
      id: row['id'] as String,
      date: DateTime.tryParse(row['date'] as String? ?? '') ?? DateTime.now(),
      mood: ((row['mood'] as num?)?.toInt() ?? 3).clamp(1, 5),
      energy: ((row['energy'] as num?)?.toInt() ?? 3).clamp(1, 5),
      sleepHours: (row['sleep_hours'] as num?)?.toDouble() ?? 8,
      note: row['note'] as String? ?? '',
    );
  }
}
