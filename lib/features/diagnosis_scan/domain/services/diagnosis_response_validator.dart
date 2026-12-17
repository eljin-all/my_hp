import 'dart:convert';

import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';
import 'package:project_hp/features/ai/domain/services/catalog_retriever.dart';
import 'package:project_hp/features/diagnosis_scan/domain/entities/diagnosis_analysis.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/diagnosis_catalog_resolver.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/icd_code_parser.dart';

class DiagnosisAiValidation {
  final List<DiagnosisMatch> matches;
  final List<String> unmatched;

  const DiagnosisAiValidation({
    required this.matches,
    required this.unmatched,
  });
}

/// Разбирает и строго валидирует ответ AI: оставляет только записи,
/// которые реально находятся в `catalog.db` с учётом пола, и отбрасывает
/// классы МКБ-10, не являющиеся болезнями (R, S–T, V–Y, Z).
class DiagnosisResponseValidator {
  DiagnosisResponseValidator(CatalogRetriever catalog)
      : _resolver = DiagnosisCatalogResolver(catalog);

  final DiagnosisCatalogResolver _resolver;

  static const int maxMatches = 5;
  static const int maxUnmatched = 8;

  Future<DiagnosisAiValidation> validate({
    required String content,
    required String gender,
  }) async {
    final json = extractJson(content);
    final matches = <DiagnosisMatch>[];
    final byId = <String, DiagnosisMatch>{};
    final unmatched = <String>[];

    void addUnmatched(String value) {
      final cleaned = value.trim();
      if (cleaned.isEmpty) return;
      if (unmatched.any((e) => e.toLowerCase() == cleaned.toLowerCase())) {
        return;
      }
      if (unmatched.length < maxUnmatched) unmatched.add(cleaned);
    }

    final rawDiagnoses = json['diagnoses'];
    if (rawDiagnoses is List) {
      for (final raw in rawDiagnoses) {
        if (raw is! Map) continue;
        if (byId.length >= maxMatches) break;
        final item = Map<String, dynamic>.from(raw);
        final code = _string(item['code']).trim();
        final name = _string(item['name']).trim();
        if (code.isEmpty && name.isEmpty) continue;
        if (code.isNotEmpty && !IcdCodeParser.isDiseaseClassCode(code)) {
          // Симптомы, травмы, внешние причины и факторы — не болезни.
          continue;
        }
        var disease = code.isNotEmpty
            ? await _resolver.resolveByCode(code, gender)
            : null;
        disease ??= name.isNotEmpty
            ? await _resolver.resolveByName(name, gender)
            : null;
        if (disease == null) {
          addUnmatched(
            name.isNotEmpty && code.isNotEmpty ? '$name ($code)' : (name.isNotEmpty ? name : code),
          );
          continue;
        }
        final resolved = disease;
        final candidate = DiagnosisMatch(
          disease: resolved,
          confidence: _confidence(item['confidence']),
          evidence: _clip(_string(item['evidence']).trim(), 300),
          reason: _clip(_string(item['reason']).trim(), 200),
          questionable: _bool(item['questionable']),
          fromAi: true,
        );
        final existing = byId[resolved.id];
        if (existing == null) {
          byId[resolved.id] = candidate;
          matches.add(candidate);
        } else if (candidate.confidence > existing.confidence &&
            !existing.questionable) {
          byId[resolved.id] = candidate;
          final index = matches.indexWhere((m) => m.id == resolved.id);
          if (index >= 0) matches[index] = candidate;
        } else if (!candidate.questionable && existing.questionable) {
          final merged = existing.copyWith(
            questionable: false,
            confidence: candidate.confidence > existing.confidence
                ? candidate.confidence
                : existing.confidence,
          );
          byId[resolved.id] = merged;
          final index = matches.indexWhere((m) => m.id == resolved.id);
          if (index >= 0) matches[index] = merged;
        }
      }
    }

    final rawUnmatched = json['unmatched'];
    if (rawUnmatched is List) {
      for (final item in rawUnmatched) {
        if (item is String) addUnmatched(item);
      }
    }

    return DiagnosisAiValidation(matches: matches, unmatched: unmatched);
  }

  static Map<String, dynamic> extractJson(String content) {
    var text = content.trim();
    if (text.startsWith('```')) {
      text = text.replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '');
      if (text.endsWith('```')) {
        text = text.substring(0, text.length - 3);
      }
    }
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start == -1 || end == -1 || end <= start) {
      throw const AiException(
        AiErrorType.badResponse,
        'AI вернул ответ не в JSON.',
      );
    }
    try {
      final decoded = jsonDecode(text.substring(start, end + 1));
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // Ниже отдадим понятную ошибку.
    }
    throw const AiException(
      AiErrorType.badResponse,
      'Не получилось разобрать ответ AI.',
    );
  }

  static String _string(dynamic value) => value == null ? '' : value.toString();

  static double _confidence(dynamic value) {
    final parsed = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '') ?? 0.5;
    return parsed.clamp(0.0, 1.0).toDouble();
  }

  static bool _bool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = value?.toString().trim().toLowerCase();
    return text == 'true' || text == 'да' || text == '1';
  }

  static String _clip(String value, int maxLength) {
    if (value.length <= maxLength) return value;
    return '${value.substring(0, maxLength).trim()}…';
  }
}
