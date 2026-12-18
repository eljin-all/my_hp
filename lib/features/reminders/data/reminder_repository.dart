import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/core/time/clock.dart';
import 'package:project_hp/features/reminders/domain/entities/reminder.dart';

class ReminderRepository {
  ReminderRepository(this._database, {Clock? clock})
    : _clock = clock ?? const SystemClock();

  final AppDatabase _database;
  final Clock _clock;

  Future<Database> get _db => _database.database;

  Future<List<Reminder>> getReminders() async {
    final db = await _db;
    final rows = await db.query('reminders', orderBy: 'minutes ASC, id ASC');
    return rows.map(_fromRow).toList();
  }

  Future<Reminder> saveReminder(Reminder reminder) async {
    final db = await _db;
    final title = reminder.title.trim();
    final minutes = reminder.minutes.clamp(0, 1439).toInt();
    final mask = reminder.weekdaysMask.clamp(1, Reminder.allDaysMask).toInt();
    final values = <String, Object?>{
      'title': title.isEmpty ? 'Напоминание' : title,
      'minutes': minutes,
      'weekdays': mask,
      'enabled': reminder.enabled ? 1 : 0,
    };
    final id = reminder.id;
    if (id == null) {
      final createdAt = reminder.createdAt ?? _clock.now();
      final insertedId = await db.insert('reminders', {
        ...values,
        'created_at': createdAt.toIso8601String(),
      });
      return Reminder(
        id: insertedId,
        title: values['title'] as String,
        minutes: minutes,
        weekdaysMask: mask,
        enabled: reminder.enabled,
        createdAt: createdAt,
      );
    }
    final updated = await db.update(
      'reminders',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      // Запись с таким id не найдена (например, после сброса БД) — создаём.
      final createdAt = reminder.createdAt ?? _clock.now();
      await db.insert('reminders', {
        'id': id,
        ...values,
        'created_at': createdAt.toIso8601String(),
      });
    }
    return reminder.copyWith(
      title: values['title'] as String,
      minutes: minutes,
      weekdaysMask: mask,
    );
  }

  Future<void> deleteReminder(int id) async {
    final db = await _db;
    await db.delete('reminders', where: 'id = ?', whereArgs: [id]);
  }

  Reminder _fromRow(Map<String, Object?> row) {
    return Reminder(
      id: (row['id'] as num).toInt(),
      title: row['title'] as String? ?? 'Напоминание',
      minutes: ((row['minutes'] as num?)?.toInt() ?? 0).clamp(0, 1439).toInt(),
      weekdaysMask: ((row['weekdays'] as num?)?.toInt() ?? Reminder.allDaysMask)
          .clamp(1, Reminder.allDaysMask)
          .toInt(),
      enabled: (row['enabled'] as num?)?.toInt() == 1,
      createdAt: DateTime.tryParse(row['created_at'] as String? ?? ''),
    );
  }
}
