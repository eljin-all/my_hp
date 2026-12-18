import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/core/time/clock.dart';
import 'package:project_hp/features/weekly_summary/domain/entities/weekly_summary.dart';

class WeeklyPlanRepository {
  WeeklyPlanRepository(this._database, {Clock? clock})
    : _clock = clock ?? const SystemClock();

  final AppDatabase _database;
  final Clock _clock;

  Future<Database> get _db => _database.database;

  Future<List<WeeklyPlanItem>> getItemsForWeek(DateTime weekStart) async {
    final db = await _db;
    final key = _dateKey(weekStartOf(weekStart));
    final rows = await db.query(
      'weekly_plan_items',
      where: 'week_start = ?',
      whereArgs: [key],
      orderBy: 'id ASC',
    );
    return rows.map(_fromRow).whereType<WeeklyPlanItem>().toList();
  }

  Future<void> replacePlan(
    DateTime weekStart,
    List<WeeklyPlanItem> items,
  ) async {
    final db = await _db;
    final week = weekStartOf(weekStart);
    final key = _dateKey(week);
    await db.transaction((txn) async {
      final existingRows = await txn.query(
        'weekly_plan_items',
        columns: ['title', 'done_mask'],
        where: 'week_start = ?',
        whereArgs: [key],
      );
      final existingMasks = <String, int>{};
      for (final row in existingRows) {
        final title = (row['title'] ?? '').toString().trim().toLowerCase();
        final mask = (row['done_mask'] as num?)?.toInt() ?? 0;
        if (title.isNotEmpty) existingMasks[title] = mask;
      }
      await txn.delete(
        'weekly_plan_items',
        where: 'week_start = ?',
        whereArgs: [key],
      );
      final seen = <String>{};
      for (final item in items) {
        final title = item.title.trim();
        if (title.isEmpty) continue;
        final normalized = title.toLowerCase();
        if (!seen.add(normalized)) continue;
        final doneMask = existingMasks[normalized] ?? item.doneMask;
        await txn.insert('weekly_plan_items', {
          'week_start': key,
          'title': title,
          'icon_key': item.iconKey,
          'target_days': item.targetDays.clamp(1, 7).toInt(),
          'done_mask': doneMask.clamp(0, 127).toInt(),
          'created_at': (item.createdAt ?? _clock.now()).toIso8601String(),
        });
      }
    });
  }

  Future<void> toggleDay(int itemId, int weekdayIndex) async {
    if (weekdayIndex < 0 || weekdayIndex > 6) return;
    final db = await _db;
    final rows = await db.query(
      'weekly_plan_items',
      columns: ['done_mask'],
      where: 'id = ?',
      whereArgs: [itemId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final current = (rows.first['done_mask'] as num?)?.toInt() ?? 0;
    final next = current ^ (1 << weekdayIndex);
    await db.update(
      'weekly_plan_items',
      {'done_mask': next.clamp(0, 127).toInt()},
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  Future<void> deleteItem(int itemId) async {
    final db = await _db;
    await db.delete('weekly_plan_items', where: 'id = ?', whereArgs: [itemId]);
  }

  WeeklyPlanItem? _fromRow(Map<String, Object?> row) {
    final id = (row['id'] as num?)?.toInt();
    final weekStart = DateTime.tryParse(row['week_start'] as String? ?? '');
    final title = (row['title'] ?? '').toString().trim();
    if (weekStart == null || title.isEmpty) return null;
    return WeeklyPlanItem(
      id: id,
      weekStart: weekStartOf(weekStart),
      title: title,
      iconKey: (row['icon_key'] ?? 'check').toString(),
      targetDays: ((row['target_days'] as num?)?.toInt() ?? 3)
          .clamp(1, 7)
          .toInt(),
      doneMask: ((row['done_mask'] as num?)?.toInt() ?? 0)
          .clamp(0, 127)
          .toInt(),
      createdAt: DateTime.tryParse(row['created_at'] as String? ?? ''),
    );
  }

  static String _dateKey(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
