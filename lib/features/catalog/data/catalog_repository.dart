import 'package:sqflite/sqflite.dart';

import 'package:project_hp/features/catalog/data/catalog_database.dart';
import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/catalog/domain/entities/catalog_candidates.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_matcher.dart';
import 'package:project_hp/features/references/domain/entities/reference_entities.dart';

class CatalogRepository {
  CatalogRepository(this._database);

  final CatalogDatabase _database;

  List<Trauma>? _traumasCache;
  List<Activity>? _activitiesCache;

  Future<Database> get _db => _database.database;

  /// В catalog.db пол хранится как `m` / `f` / пустая строка (общие записи).
  static String _dbGender(String gender) => gender == 'female' ? 'f' : 'm';

  String _genderClause() => "(gender = '' OR gender = ?)";

  Future<List<Disease>> getDiseases({
    required String gender,
    String? system,
    String? query,
    int? limit,
  }) async {
    final db = await _db;
    final where = <String>[_genderClause()];
    final args = <Object?>[_dbGender(gender)];

    final systemId = system?.trim();
    if (systemId != null && systemId.isNotEmpty) {
      where.add('system = ?');
      args.add(systemId);
    }
    final q = _normalizeSearch(query ?? '');
    if (q.isNotEmpty) {
      final pattern = '%${_escapeLike(q)}%';
      where.add(
        "(name_lower LIKE ? ESCAPE '\\' OR code_lower LIKE ? ESCAPE '\\')",
      );
      args.add(pattern);
      args.add(pattern);
    }

    final rows = await db.query(
      'diseases',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'id COLLATE NOCASE ASC',
      limit: limit,
    );
    return rows.map(Disease.fromDb).toList();
  }

  Future<List<Disease>> getDiseasesByIds(
    List<String> ids, {
    required String gender,
  }) async {
    if (ids.isEmpty) return const [];
    final db = await _db;
    final resultById = <String, Disease>{};
    const chunkSize = 400;
    for (var start = 0; start < ids.length; start += chunkSize) {
      final chunk = ids.sublist(
        start,
        start + chunkSize > ids.length ? ids.length : start + chunkSize,
      );
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await db.query(
        'diseases',
        where: 'id IN ($placeholders) AND ${_genderClause()}',
        whereArgs: [...chunk, _dbGender(gender)],
      );
      for (final row in rows) {
        final disease = Disease.fromDb(row);
        resultById[disease.id] = disease;
      }
    }
    return [
      for (final id in ids)
        if (resultById[id] != null) resultById[id]!,
    ];
  }

  Future<List<Trauma>> getTraumas() async {
    final cached = _traumasCache;
    if (cached != null) return cached;
    final db = await _db;
    final rows = await db.query('traumas', orderBy: 'id ASC');
    final list = rows.map(Trauma.fromDb).toList();
    _traumasCache = list;
    return list;
  }

  Future<List<Trauma>> getTraumasByIds(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final all = await getTraumas();
    final byId = {for (final t in all) t.id: t};
    return [
      for (final id in ids)
        if (byId[id] != null) byId[id]!,
    ];
  }

  Future<List<Activity>> getActivities() async {
    final cached = _activitiesCache;
    if (cached != null) return cached;
    final db = await _db;
    final rows = await db.query('activities', orderBy: 'id ASC');
    final list = rows.map(Activity.fromDb).toList();
    _activitiesCache = list;
    return list;
  }

  Future<List<Activity>> getActivitiesByIds(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final all = await getActivities();
    final byId = {for (final a in all) a.id: a};
    return [
      for (final id in ids)
        if (byId[id] != null) byId[id]!,
    ];
  }

  Future<Disease?> resolveDisease({
    required String code,
    required String name,
    required String gender,
  }) async {
    final db = await _db;
    final dbGender = _dbGender(gender);
    final rawCode = code.trim().toUpperCase().replaceAll(' ', '');
    final cleanedCode = rawCode.replaceAll(RegExp(r'[*+]'), '');
    if (cleanedCode.isNotEmpty) {
      final codeLower = cleanedCode.toLowerCase();
      final rows = await db.query(
        'diseases',
        where:
            "(code_lower = ? OR code_lower LIKE ? ESCAPE '\\') AND ${_genderClause()}",
        whereArgs: [codeLower, '${_escapeLike(codeLower)}\\_%', dbGender],
        limit: 1,
      );
      if (rows.isNotEmpty) return Disease.fromDb(rows.first);
    }

    final query = _normalizeSearch(name);
    if (query.isEmpty) return null;

    final exactRows = await db.query(
      'diseases',
      where: 'name_lower = ? AND ${_genderClause()}',
      whereArgs: [query, dbGender],
      limit: 1,
    );
    if (exactRows.isNotEmpty) return Disease.fromDb(exactRows.first);

    final tokens = CatalogMatcher.tokenize(query);
    final where = <String>[_genderClause()];
    final args = <Object?>[dbGender];
    if (tokens.isEmpty) {
      final pattern = '%${_escapeLike(query)}%';
      where.add(
        "(name_lower LIKE ? ESCAPE '\\' OR code_lower LIKE ? ESCAPE '\\')",
      );
      args.add(pattern);
      args.add(pattern);
    } else {
      final parts = <String>[];
      for (final token in tokens) {
        parts.add("name_lower LIKE ? ESCAPE '\\'");
        args.add('%${_escapeLike(token)}%');
      }
      where.add('(${parts.join(' OR ')})');
    }
    final rows = await db.query(
      'diseases',
      columns: ['id', 'name', 'hp', 'system'],
      where: where.join(' AND '),
      whereArgs: args,
      limit: 400,
    );
    final candidates = rows.map(Disease.fromDb).toList();
    return CatalogMatcher.resolveDisease(
      code: cleanedCode,
      name: name,
      diseases: candidates,
    );
  }

  /// Сужает 15 тысяч болезней средствами SQLite, затем применяет
  /// тот же скоринг, что и раньше, к найденным кандидатам.
  Future<CatalogCandidates> findCandidates({
    required String text,
    required String gender,
    int diseaseLimit = 28,
  }) async {
    final db = await _db;
    final normalized = _normalize(text);
    final tokens = CatalogMatcher.tokenize(normalized);

    final where = <String>[_genderClause()];
    final args = <Object?>[_dbGender(gender)];
    if (tokens.isNotEmpty) {
      final parts = <String>[];
      for (final token in tokens) {
        final pattern = '%${_escapeLike(token)}%';
        parts.add("name_lower LIKE ? ESCAPE '\\'");
        parts.add("code_lower LIKE ? ESCAPE '\\'");
        args.add(pattern);
        args.add(pattern);
      }
      where.add('(${parts.join(' OR ')})');
    } else if (normalized.isNotEmpty) {
      final pattern = '%${_escapeLike(normalized)}%';
      where.add(
        "(name_lower LIKE ? ESCAPE '\\' OR code_lower LIKE ? ESCAPE '\\')",
      );
      args.add(pattern);
      args.add(pattern);
    } else {
      return CatalogCandidates(
        diseases: const [],
        traumas: (await getTraumas()),
        activities: (await getActivities()),
      );
    }

    final rows = await db.query(
      'diseases',
      columns: ['id', 'name', 'hp', 'system'],
      where: where.join(' AND '),
      whereArgs: args,
    );
    final matchedDiseases = rows.map(Disease.fromDb).toList();
    final traumas = await getTraumas();
    final activities = await getActivities();

    return CatalogMatcher.find(
      text: text,
      diseases: matchedDiseases,
      traumas: traumas,
      activities: activities,
      diseaseLimit: diseaseLimit,
    );
  }

  Future<List<FoodItem>> getFoods({String? query, int? limit}) async {
    final db = await _db;
    final q = _normalizeSearch(query ?? '');
    final where = <String>[];
    final args = <Object?>[];
    if (q.isNotEmpty) {
      final pattern = '%${_escapeLike(q)}%';
      where.add(
        "(name_lower LIKE ? ESCAPE '\\' OR category_lower LIKE ? ESCAPE '\\')",
      );
      args.add(pattern);
      args.add(pattern);
    }
    final rows = await db.query(
      'foods',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'category COLLATE NOCASE ASC, name_lower ASC',
      limit: limit,
    );
    return rows.map(FoodItem.fromDb).toList();
  }

  Future<List<ReferenceEntry>> getReferenceEntries(
    ReferenceSection section, {
    String? query,
    int? limit,
  }) async {
    final table = switch (section) {
      ReferenceSection.habits => 'habits',
      ReferenceSection.skin => 'skin_conditions',
      ReferenceSection.dental => 'dental_conditions',
      ReferenceSection.labs => 'lab_tests',
      ReferenceSection.vaccinations => 'vaccinations',
      ReferenceSection.doctorVisits => 'doctor_visits',
    };
    final db = await _db;
    final q = _normalizeSearch(query ?? '');
    final where = <String>[];
    final args = <Object?>[];
    if (q.isNotEmpty) {
      final pattern = '%${_escapeLike(q)}%';
      where.add(
        "(name_lower LIKE ? ESCAPE '\\' OR category_lower LIKE ? ESCAPE '\\' "
        "OR description_lower LIKE ? ESCAPE '\\')",
      );
      args.add(pattern);
      args.add(pattern);
      args.add(pattern);
    }
    final rows = await db.query(
      table,
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'category COLLATE NOCASE ASC, name_lower ASC',
      limit: limit,
    );
    return rows.map(ReferenceEntry.fromDb).toList();
  }

  static String _normalize(String text) {
    return text
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'[^а-яa-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Нормализация пользовательского поиска: сохраняем точки/дефисы,
  /// чтобы находить коды МКБ-10 вида `G43.0` и названия с пунктуацией.
  static String _normalizeSearch(String text) {
    return text
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _escapeLike(String value) {
    return value
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_');
  }
}
