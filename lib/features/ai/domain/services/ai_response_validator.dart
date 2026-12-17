import 'dart:convert';

import 'package:project_hp/features/ai/domain/entities/ai_context.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/ai/domain/services/catalog_retriever.dart';
import 'package:project_hp/features/ai/domain/services/safety_service.dart';
import 'package:project_hp/features/hp/domain/services/hp_service.dart';

/// Разбирает и строго валидирует JSON-ответ AI:
/// оставляет только существующие записи каталога, приводит параметры
/// к допустимым шкалам, отбрасывает болезни-симптомы (R/S–T/V–Y/Z),
/// ограничивает урон «возможных болезней» и дедуплицирует.
class AiResponseValidator {
  AiResponseValidator(this._catalog);

  final CatalogRetriever _catalog;

  Future<AiResult> validate({
    required String content,
    required AiContext context,
    String? model,
    String? promptVersion,
    int? latencyMs,
  }) async {
    final json = extractJson(content);
    final suggestions = _parseSuggestions(json, context);
    final possibleDiseases = await _parsePossibleDiseases(
      json,
      context,
      suggestions,
    );
    final unmatched = <String>[];
    final rawUnmatched = json['unmatched'];
    if (rawUnmatched is List) {
      for (final item in rawUnmatched) {
        if (item is String && item.trim().isNotEmpty) {
          unmatched.add(item.trim());
        }
      }
    }

    final reply = _string(json['reply']).trim();
    final medicationMarks = _parseMedicationMarks(json, context);
    final clarifyingQuestion = _clipReply(
      _string(json['clarifying_question'])
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
      220,
    );
    return AiResult(
      reply: reply.isEmpty ? 'Вот что можно добавить в дневник.' : reply,
      summary: _string(json['summary']).trim(),
      suggestions: suggestions,
      possibleDiseases: possibleDiseases,
      unmatched: unmatched,
      medicationMarks: medicationMarks,
      clarifyingQuestion: clarifyingQuestion,
      model: model,
      promptVersion: promptVersion,
      latencyMs: latencyMs,
    );
  }

  static String _clipReply(String value, int maxLength) {
    if (value.length <= maxLength) return value;
    return '${value.substring(0, maxLength).trim()}…';
  }

  List<AiMedicationMark> _parseMedicationMarks(
    Map<String, dynamic> json,
    AiContext context,
  ) {
    final marks = <AiMedicationMark>[];
    final raw = json['medication_marks'];
    if (raw is! List) return marks;
    final coursesById = {
      for (final course in context.medicationCourses) course.id: course,
    };
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final courseId = int.tryParse(_string(map['course_id']).trim());
      if (courseId == null) continue;
      final course = coursesById[courseId];
      if (course == null) continue;
      int? minutes;
      final parsedTime = _parseTime(_string(map['time']).trim());
      if (parsedTime != null && course.times.contains(parsedTime)) {
        minutes = parsedTime;
      } else if (parsedTime != null) {
        continue;
      } else if (course.times.length == 1) {
        minutes = course.times.first;
      }
      final key = '$courseId:${minutes ?? -1}';
      if (!seen.add(key)) continue;
      marks.add(
        AiMedicationMark(
          courseId: course.id,
          courseName: course.name,
          dosage: course.dosage,
          minutes: minutes,
          reason: _string(map['reason']).trim(),
        ),
      );
      if (marks.length >= 3) break;
    }
    return marks;
  }

  static int? _parseTime(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value);
    if (match == null) return null;
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  Map<String, dynamic> extractJson(String content) {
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
    } catch (_) {
      // Ниже отдадим понятную ошибку.
    }
    throw const AiException(
      AiErrorType.badResponse,
      'Не получилось разобрать ответ AI.',
    );
  }

  List<AiSuggestion> _parseSuggestions(
    Map<String, dynamic> json,
    AiContext context,
  ) {
    final candidates = context.candidates;
    final diseaseById = {for (final d in candidates.diseases) d.id: d};
    final traumaById = {for (final t in candidates.traumas) t.id.toString(): t};
    final activityById = {
      for (final a in candidates.activities) a.id.toString(): a,
    };

    final suggestions = <AiSuggestion>[];
    final seen = <String>{};
    final rawSuggestions = json['suggestions'];
    if (rawSuggestions is! List) return suggestions;
    for (final raw in rawSuggestions) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final type = _typeFromString(
        item['type'] is String ? item['type'] as String : null,
      );
      if (type == null) continue;
      final id = _string(item['id']).trim();
      if (id.isEmpty) continue;
      if (!seen.add('${type.name}:$id')) continue;

      AiSuggestion? suggestion;
      switch (type) {
        case AiSuggestionType.disease:
          final disease = diseaseById[id];
          if (disease == null) continue;
          final scale = HpService.diseaseScale(disease);
          final param = _param(item['param'], scale.min, scale.max);
          suggestion = AiSuggestion(
            type: type,
            id: disease.id,
            name: disease.name,
            param: param,
            confidence: _confidence(item['confidence']),
            reason: _string(item['reason']).trim(),
            hpEffect: -HpService.calculateDiseaseEffect(disease, param).round(),
          );
          break;
        case AiSuggestionType.trauma:
          final trauma = traumaById[id];
          if (trauma == null) continue;
          final scale = HpService.traumaScale(trauma);
          final param = _param(item['param'], scale.min, scale.max);
          suggestion = AiSuggestion(
            type: type,
            id: id,
            name: trauma.name,
            param: param,
            confidence: _confidence(item['confidence']),
            reason: _string(item['reason']).trim(),
            hpEffect: -HpService.calculateTraumaEffect(trauma, param).round(),
          );
          break;
        case AiSuggestionType.activity:
          final activity = activityById[id];
          if (activity == null) continue;
          final scale = HpService.activityScale(activity);
          final param = _param(item['param'], scale.min, scale.max);
          suggestion = AiSuggestion(
            type: type,
            id: id,
            name: activity.name,
            param: param,
            confidence: _confidence(item['confidence']),
            reason: _string(item['reason']).trim(),
            hpEffect:
                HpService.calculateActivityEffect(activity, param).round(),
          );
          break;
      }
      suggestions.add(suggestion);
    }
    return suggestions;
  }

  Future<List<AiSuggestion>> _parsePossibleDiseases(
    Map<String, dynamic> json,
    AiContext context,
    List<AiSuggestion> suggestions,
  ) async {
    final possibleDiseases = <AiSuggestion>[];
    final rawPossible = json['possible_diseases'];
    if (rawPossible is! List) return possibleDiseases;
    final damageLimit = possibleHpLimit(context.userText);

    for (final raw in rawPossible) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final disease = await _catalog.resolveDisease(
        code: _string(item['code']),
        name: _string(item['name']),
        gender: context.gender,
      );
      if (disease == null) continue;
      // Симптомы (R), травмы (S–T), внешние причины (V–Y) и факторы (Z) —
      // не болезни, их не показываем в блоке возможных болезней.
      final firstChar = disease.id.isEmpty ? '' : disease.id[0].toUpperCase();
      if ('RSTVWXYZ'.contains(firstChar)) continue;
      final alreadySuggested = suggestions.any(
        (s) => s.type == AiSuggestionType.disease && s.id == disease.id,
      );
      if (alreadySuggested ||
          possibleDiseases.any((s) => s.id == disease.id)) {
        continue;
      }
      final scale = HpService.diseaseScale(disease);
      final param = _param(
        item['param'] ?? scale.min,
        scale.min,
        scale.max,
      );
      // Для лёгкого одиночного симптома отсекаем болезни с большим уроном.
      final damage = HpService.calculateDiseaseEffect(disease, param);
      if (damage > damageLimit) continue;
      possibleDiseases.add(
        AiSuggestion(
          type: AiSuggestionType.disease,
          id: disease.id,
          name: disease.name,
          param: param,
          confidence: _confidence(item['confidence']),
          reason: _string(item['reason']).trim(),
          isPossible: true,
          hpEffect: -damage.round(),
        ),
      );
      if (possibleDiseases.length >= 3) break;
    }
    return possibleDiseases;
  }

  /// Максимальный урон по HP для «возможной болезни» при минимальной силе.
  /// Для одного лёгкого симптома без красных флагов — 10 HP, для более
  /// сложной картины — 20 HP; при красных флагах ограничения нет.
  static double possibleHpLimit(String text) {
    if (SafetyService.hasEmergencySigns(text)) return 70;
    final lower = text.toLowerCase().replaceAll('ё', 'е');
    final hasModerateSigns = RegExp(
      r'(температур\w*\s*(3[89]|[4-9]\d)|сильн\w*\s+(боль|голов|кашел|одышк|слабост|температур)|резк|внезапн|несколько\s+дн|неделю|дольше|кров|одышк|рвот|судорог|онем|обморок|потер\w*\s+сознан|сотряс)',
    ).hasMatch(lower);
    final symptomCues = RegExp(
      r'(бол|тошн|рвот|кашел|температур|слабост|головокруж|одышк|насморк|горл|живот|сып|зуд|бессонниц|плохо\s+спал|устал)',
    ).allMatches(lower).length;
    final complexPicture = hasModerateSigns || symptomCues >= 2;
    return complexPicture ? 20 : 10;
  }

  String _string(dynamic value) => value == null ? '' : value.toString();

  AiSuggestionType? _typeFromString(String? value) {
    switch (value) {
      case 'activity':
        return AiSuggestionType.activity;
      case 'trauma':
      case 'symptom':
        return AiSuggestionType.trauma;
      case 'disease':
        return AiSuggestionType.disease;
      default:
        return null;
    }
  }

  double _param(dynamic value, int min, int max) {
    final parsed = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '') ?? min.toDouble();
    return parsed.clamp(min.toDouble(), max.toDouble()).toDouble();
  }

  double _confidence(dynamic value) {
    final parsed = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '') ?? 0.5;
    return parsed.clamp(0.0, 1.0).toDouble();
  }
}
