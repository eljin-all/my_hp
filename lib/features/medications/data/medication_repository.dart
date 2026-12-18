import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/core/time/clock.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/medications/domain/entities/medication_intake.dart';
import 'package:project_hp/features/medications/domain/entities/medication_summary.dart';

class MedicationRepository {
  MedicationRepository(this._database, {Clock? clock})
    : _clock = clock ?? const SystemClock();

  final AppDatabase _database;
  final Clock _clock;

  Future<Database> get _db => _database.database;

  Future<List<MedicationCourse>> getCourses() async {
    final db = await _db;
    final rows = await db.query(
      'medications',
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(_courseFromRow).toList();
  }

  Future<MedicationCourse> saveCourse(MedicationCourse course) async {
    final name = course.name.trim();
    if (name.isEmpty) {
      throw ArgumentError('Название лекарства не может быть пустым');
    }
    final start = MedicationCourse.dateOnly(course.startDate);
    final end = course.endDate == null
        ? null
        : MedicationCourse.dateOnly(course.endDate!);
    if (end != null && end.isBefore(start)) {
      throw ArgumentError('Дата окончания не может быть раньше даты начала');
    }
    final times =
        course.times
            .map((minutes) => minutes.clamp(0, 1439).toInt())
            .toSet()
            .toList()
          ..sort();
    if (times.isEmpty) times.add(9 * 60);
    final values = <String, Object?>{
      'name': name,
      'dosage': course.dosage.trim(),
      'notes': course.notes.trim(),
      'start_date': MedicationIntake.formatDateKey(start),
      'end_date': end == null ? null : MedicationIntake.formatDateKey(end),
      'times': jsonEncode(times),
      'remind': course.remind ? 1 : 0,
    };
    final db = await _db;
    final id = course.id;
    if (id == null) {
      final createdAt = course.createdAt ?? _clock.now();
      final insertedId = await db.insert('medications', {
        ...values,
        'created_at': createdAt.toIso8601String(),
      });
      return MedicationCourse(
        id: insertedId,
        name: name,
        dosage: values['dosage'] as String,
        notes: values['notes'] as String,
        startDate: start,
        endDate: end,
        times: List.unmodifiable(times),
        remind: course.remind,
        createdAt: createdAt,
      );
    }
    final updated = await db.update(
      'medications',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      final createdAt = course.createdAt ?? _clock.now();
      await db.insert('medications', {
        'id': id,
        ...values,
        'created_at': createdAt.toIso8601String(),
      });
    }
    return MedicationCourse(
      id: id,
      name: name,
      dosage: values['dosage'] as String,
      notes: values['notes'] as String,
      startDate: start,
      endDate: end,
      times: List.unmodifiable(times),
      remind: course.remind,
      createdAt: course.createdAt,
    );
  }

  Future<void> deleteCourse(int id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        'medication_intakes',
        where: 'medication_id = ?',
        whereArgs: [id],
      );
      await txn.delete('medications', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<MedicationIntake>> getIntakes() async {
    final db = await _db;
    final rows = await db.query(
      'medication_intakes',
      orderBy: 'date ASC, minutes ASC, id ASC',
    );
    return rows.map(_intakeFromRow).whereType<MedicationIntake>().toList();
  }

  /// Последние отметки о приёме, сначала новые (без сортировки в памяти).
  Future<List<MedicationIntake>> getRecentIntakes({int limit = 30}) async {
    final db = await _db;
    final rows = await db.query(
      'medication_intakes',
      orderBy: 'date DESC, minutes DESC, taken_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(_intakeFromRow).whereType<MedicationIntake>().toList();
  }

  /// Лёгкая сводка для профиля без загрузки всех курсов и отметок.
  Future<MedicationSummary> getSummary(DateTime now) async {
    final db = await _db;
    final today = MedicationIntake.formatDateKey(
      MedicationCourse.dateOnly(now),
    );
    final totalRows = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM medications',
    );
    final activeRows = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM medications '
      'WHERE start_date <= ? AND (end_date IS NULL OR end_date >= ?)',
      [today, today],
    );
    final total = (totalRows.first['count'] as num?)?.toInt() ?? 0;
    final active = (activeRows.first['count'] as num?)?.toInt() ?? 0;
    return MedicationSummary(totalCourses: total, activeCourses: active);
  }

  Future<void> setIntakeTaken({
    required int medicationId,
    required DateTime date,
    required int minutes,
    required bool taken,
  }) async {
    final db = await _db;
    final day = MedicationCourse.dateOnly(date);
    final dateKey = MedicationIntake.formatDateKey(day);
    final safeMinutes = minutes.clamp(0, 1439).toInt();
    if (!taken) {
      await db.delete(
        'medication_intakes',
        where: 'medication_id = ? AND date = ? AND minutes = ?',
        whereArgs: [medicationId, dateKey, safeMinutes],
      );
      return;
    }
    await db.insert('medication_intakes', {
      'medication_id': medicationId,
      'date': dateKey,
      'minutes': safeMinutes,
      'taken_at': _clock.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  MedicationCourse _courseFromRow(Map<String, Object?> row) {
    final id = (row['id'] as num?)?.toInt();
    final start =
        MedicationIntake.parseDateKey(row['start_date'] as String?) ??
        MedicationCourse.dateOnly(_clock.now());
    final end = MedicationIntake.parseDateKey(row['end_date'] as String?);
    final times = _decodeTimes(row['times'] as String?);
    return MedicationCourse(
      id: id,
      name: (row['name'] as String?) ?? 'Лекарство',
      dosage: (row['dosage'] as String?) ?? '',
      notes: (row['notes'] as String?) ?? '',
      startDate: start,
      endDate: end,
      times: List.unmodifiable(times),
      remind: ((row['remind'] as num?)?.toInt() ?? 1) == 1,
      createdAt: DateTime.tryParse(row['created_at'] as String? ?? ''),
    );
  }

  MedicationIntake? _intakeFromRow(Map<String, Object?> row) {
    final medicationId = (row['medication_id'] as num?)?.toInt();
    final date = MedicationIntake.parseDateKey(row['date'] as String?);
    final minutes = (row['minutes'] as num?)?.toInt();
    if (medicationId == null || date == null || minutes == null) return null;
    return MedicationIntake(
      medicationId: medicationId,
      date: date,
      minutes: minutes.clamp(0, 1439).toInt(),
      takenAt:
          DateTime.tryParse(row['taken_at'] as String? ?? '') ?? _clock.now(),
    );
  }

  static List<int> _decodeTimes(String? raw) {
    if (raw == null || raw.trim().isEmpty) return [9 * 60];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final list =
            decoded
                .whereType<num>()
                .map((value) => value.toInt().clamp(0, 1439).toInt())
                .toSet()
                .toList()
              ..sort();
        if (list.isNotEmpty) return list;
      }
    } catch (_) {
      // Ниже старый формат через запятую.
    }
    final parsed =
        raw
            .split(',')
            .map((part) => int.tryParse(part.trim()))
            .whereType<int>()
            .map((value) => value.clamp(0, 1439).toInt())
            .toSet()
            .toList()
          ..sort();
    return parsed.isEmpty ? [9 * 60] : parsed;
  }
}
