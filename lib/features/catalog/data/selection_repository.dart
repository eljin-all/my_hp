import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma_details.dart';

/// Выбранные болезни, симптомы и активности вместе с параметрами.
class SelectionRepository {
  SelectionRepository(this._database);

  final AppDatabase _database;

  Future<Database> get _db => _database.database;

  // ---------- diseases ----------

  Future<List<String>> getDiseases() async {
    final db = await _db;
    final rows = await db.query(
      'selected_diseases',
      columns: ['disease_id'],
      orderBy: 'sort_order ASC',
    );
    return rows.map((r) => r['disease_id'] as String).toList();
  }

  Future<Map<String, double>> getDiseaseParams() async {
    final db = await _db;
    final rows = await db.query(
      'selected_diseases',
      columns: ['disease_id', 'param'],
    );
    return {
      for (final row in rows)
        row['disease_id'] as String: (row['param'] as num).toDouble(),
    };
  }

  Future<double?> getDiseaseParam(String id) async {
    final db = await _db;
    final rows = await db.query(
      'selected_diseases',
      columns: ['param'],
      where: 'disease_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return (rows.first['param'] as num?)?.toDouble();
  }

  Future<void> saveDiseaseParam(String id, double value) async {
    final db = await _db;
    await db.transaction((txn) async {
      final existing = await txn.query(
        'selected_diseases',
        columns: ['disease_id'],
        where: 'disease_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        await txn.update(
          'selected_diseases',
          {'param': value},
          where: 'disease_id = ?',
          whereArgs: [id],
        );
      } else {
        final maxRows = await txn.rawQuery(
          'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next FROM selected_diseases',
        );
        final order = (maxRows.first['next'] as num?)?.toInt() ?? 0;
        await txn.insert('selected_diseases', {
          'disease_id': id,
          'param': value,
          'sort_order': order,
        });
      }
    });
  }

  Future<void> removeDiseaseParam(String id) async {
    final db = await _db;
    await db.delete(
      'selected_diseases',
      where: 'disease_id = ?',
      whereArgs: [id],
    );
  }

  Future<void> saveDiseases(List<String> ids) async {
    final unique = <String>[];
    final seen = <String>{};
    for (final id in ids) {
      if (seen.add(id)) unique.add(id);
    }
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'selected_diseases',
        columns: ['disease_id', 'param'],
      );
      final params = {
        for (final row in rows)
          row['disease_id'] as String: (row['param'] as num).toDouble(),
      };
      await txn.delete('selected_diseases');
      for (var i = 0; i < unique.length; i++) {
        final id = unique[i];
        await txn.insert('selected_diseases', {
          'disease_id': id,
          'param': params[id] ?? 1.0,
          'sort_order': i,
        });
      }
    });
  }

  // ---------- traumas ----------

  Future<List<int>> getTraumas() async {
    final db = await _db;
    final rows = await db.query(
      'selected_traumas',
      columns: ['trauma_id'],
      orderBy: 'sort_order ASC',
    );
    return rows.map((r) => (r['trauma_id'] as num).toInt()).toList();
  }

  Future<Map<int, double>> getTraumaParams() async {
    final db = await _db;
    final rows = await db.query(
      'selected_traumas',
      columns: ['trauma_id', 'param'],
    );
    return {
      for (final row in rows)
        (row['trauma_id'] as num).toInt(): (row['param'] as num).toDouble(),
    };
  }

  Future<Map<int, TraumaDetails>> getTraumaDetails() async {
    final db = await _db;
    final rows = await db.query(
      'selected_traumas',
      columns: [
        'trauma_id',
        'param',
        'started_at',
        'duration_days',
      ],
    );
    return {
      for (final row in rows)
        (row['trauma_id'] as num).toInt(): TraumaDetails(
          param: (row['param'] as num?)?.toDouble() ?? 1.0,
          startedAt: DateTime.tryParse(row['started_at'] as String? ?? ''),
          durationDays: (row['duration_days'] as num?)?.toInt(),
        ),
    };
  }

  /// Сохраняет симптом вместе с интенсивностью и необязательными
  /// датой начала/длительностью.
  Future<void> saveTraumaTracking(
    int id, {
    required double param,
    DateTime? startedAt,
    int? durationDays,
  }) async {
    final db = await _db;
    final startIso = startedAt == null
        ? null
        : DateTime(startedAt.year, startedAt.month, startedAt.day)
            .toIso8601String();
    final duration =
        (durationDays != null && durationDays > 0) ? durationDays : null;
    await db.transaction((txn) async {
      final existing = await txn.query(
        'selected_traumas',
        columns: ['trauma_id'],
        where: 'trauma_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        await txn.update(
          'selected_traumas',
          {
            'param': param,
            'started_at': startIso,
            'duration_days': duration,
          },
          where: 'trauma_id = ?',
          whereArgs: [id],
        );
      } else {
        final maxRows = await txn.rawQuery(
          'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next FROM selected_traumas',
        );
        final order = (maxRows.first['next'] as num?)?.toInt() ?? 0;
        await txn.insert('selected_traumas', {
          'trauma_id': id,
          'param': param,
          'sort_order': order,
          'started_at': startIso,
          'duration_days': duration,
        });
      }
    });
  }

  Future<double?> getTraumaParam(int id) async {
    final db = await _db;
    final rows = await db.query(
      'selected_traumas',
      columns: ['param'],
      where: 'trauma_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return (rows.first['param'] as num?)?.toDouble();
  }

  Future<void> saveTraumaParam(int id, double value) async {
    final db = await _db;
    await db.transaction((txn) async {
      final existing = await txn.query(
        'selected_traumas',
        columns: ['trauma_id'],
        where: 'trauma_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        await txn.update(
          'selected_traumas',
          {'param': value},
          where: 'trauma_id = ?',
          whereArgs: [id],
        );
      } else {
        final maxRows = await txn.rawQuery(
          'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next FROM selected_traumas',
        );
        final order = (maxRows.first['next'] as num?)?.toInt() ?? 0;
        await txn.insert('selected_traumas', {
          'trauma_id': id,
          'param': value,
          'sort_order': order,
        });
      }
    });
  }

  Future<void> removeTraumaParam(int id) async {
    final db = await _db;
    await db.delete(
      'selected_traumas',
      where: 'trauma_id = ?',
      whereArgs: [id],
    );
  }

  Future<void> saveTraumas(List<int> ids) async {
    final unique = <int>[];
    final seen = <int>{};
    for (final id in ids) {
      if (seen.add(id)) unique.add(id);
    }
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'selected_traumas',
        columns: [
          'trauma_id',
          'param',
          'started_at',
          'duration_days',
        ],
      );
      final byId = {
        for (final row in rows) (row['trauma_id'] as num).toInt(): row,
      };
      await txn.delete('selected_traumas');
      for (var i = 0; i < unique.length; i++) {
        final id = unique[i];
        final previous = byId[id];
        await txn.insert('selected_traumas', {
          'trauma_id': id,
          'param': (previous?['param'] as num?)?.toDouble() ?? 1.0,
          'sort_order': i,
          'started_at': previous?['started_at'],
          'duration_days': previous?['duration_days'],
        });
      }
    });
  }

  // ---------- activities ----------

  Future<List<int>> getActivities() async {
    final db = await _db;
    final rows = await db.query(
      'selected_activities',
      columns: ['activity_id'],
      orderBy: 'sort_order ASC',
    );
    return rows.map((r) => (r['activity_id'] as num).toInt()).toList();
  }

  Future<Map<int, double>> getActivityParams() async {
    final db = await _db;
    final rows = await db.query(
      'selected_activities',
      columns: ['activity_id', 'param'],
    );
    return {
      for (final row in rows)
        (row['activity_id'] as num).toInt(): (row['param'] as num).toDouble(),
    };
  }

  Future<double?> getActivityParam(int id) async {
    final db = await _db;
    final rows = await db.query(
      'selected_activities',
      columns: ['param'],
      where: 'activity_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return (rows.first['param'] as num?)?.toDouble();
  }

  Future<void> saveActivityParam(int id, double value) async {
    final db = await _db;
    await db.transaction((txn) async {
      final existing = await txn.query(
        'selected_activities',
        columns: ['activity_id'],
        where: 'activity_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        await txn.update(
          'selected_activities',
          {'param': value},
          where: 'activity_id = ?',
          whereArgs: [id],
        );
      } else {
        final maxRows = await txn.rawQuery(
          'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next FROM selected_activities',
        );
        final order = (maxRows.first['next'] as num?)?.toInt() ?? 0;
        await txn.insert('selected_activities', {
          'activity_id': id,
          'param': value,
          'sort_order': order,
        });
      }
    });
  }

  Future<void> removeActivityParam(int id) async {
    final db = await _db;
    await db.delete(
      'selected_activities',
      where: 'activity_id = ?',
      whereArgs: [id],
    );
  }

  Future<void> saveActivities(List<int> ids) async {
    final unique = <int>[];
    final seen = <int>{};
    for (final id in ids) {
      if (seen.add(id)) unique.add(id);
    }
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'selected_activities',
        columns: ['activity_id', 'param'],
      );
      final params = {
        for (final row in rows)
          (row['activity_id'] as num).toInt(): (row['param'] as num).toDouble(),
      };
      await txn.delete('selected_activities');
      for (var i = 0; i < unique.length; i++) {
        final id = unique[i];
        await txn.insert('selected_activities', {
          'activity_id': id,
          'param': params[id] ?? 1.0,
          'sort_order': i,
        });
      }
    });
  }

  Future<void> clearSelections() async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('selected_diseases');
      await txn.delete('selected_traumas');
      await txn.delete('selected_activities');
    });
  }
}
