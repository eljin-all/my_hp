import 'package:project_hp/features/ai/domain/entities/ai_context.dart';

enum AiSuggestionType { activity, trauma, disease }

enum AiResponseMode {
  brief,
  detailed,
  recordsOnly;

  String get label {
    switch (this) {
      case AiResponseMode.brief:
        return 'Кратко';
      case AiResponseMode.detailed:
        return 'Подробно';
      case AiResponseMode.recordsOnly:
        return 'Только записи';
    }
  }
}

class AiSuggestion {
  final AiSuggestionType type;
  final String id;
  final String name;
  final double param;
  final double confidence;
  final String reason;
  final bool isLocal;
  final bool isPossible;
  final int? hpEffect;

  const AiSuggestion({
    required this.type,
    required this.id,
    required this.name,
    required this.param,
    required this.confidence,
    required this.reason,
    this.isLocal = false,
    this.isPossible = false,
    this.hpEffect,
  });

  String get typeLabel {
    switch (type) {
      case AiSuggestionType.activity:
        return 'Активность';
      case AiSuggestionType.trauma:
        return 'Симптом / травма';
      case AiSuggestionType.disease:
        return 'Болезнь';
    }
  }

  String get paramLabel {
    switch (type) {
      case AiSuggestionType.activity:
        return '${param.toInt()} раз в неделю';
      case AiSuggestionType.trauma:
        return 'интенсивность ${param.toInt()}';
      case AiSuggestionType.disease:
        return 'степень ${param.toInt()}';
    }
  }

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'id': id,
        'name': name,
        'param': param,
        'confidence': confidence,
        'reason': reason,
        'isLocal': isLocal,
        'isPossible': isPossible,
        'hpEffect': hpEffect,
      };

  static AiSuggestion? fromJson(Map<String, dynamic> json) {
    final type = switch (json['type']) {
      'activity' => AiSuggestionType.activity,
      'trauma' || 'symptom' => AiSuggestionType.trauma,
      'disease' => AiSuggestionType.disease,
      _ => null,
    };
    if (type == null) return null;
    final id = (json['id'] ?? '').toString();
    if (id.isEmpty) return null;
    return AiSuggestion(
      type: type,
      id: id,
      name: (json['name'] ?? '').toString(),
      param: _num(json['param']),
      confidence: _num(json['confidence']),
      reason: (json['reason'] ?? '').toString(),
      isLocal: json['isLocal'] == true,
      isPossible: json['isPossible'] == true,
      hpEffect: (json['hpEffect'] as num?)?.toInt(),
    );
  }

  static double _num(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}

class AiMedicationMark {
  final int courseId;
  final String courseName;
  final String dosage;
  final int? minutes;
  final String reason;

  const AiMedicationMark({
    required this.courseId,
    required this.courseName,
    this.dosage = '',
    this.minutes,
    this.reason = '',
  });

  String get key => 'med:$courseId:${minutes ?? -1}';

  String? get timeLabel =>
      minutes == null ? null : AiMedicationCourse.timeLabel(minutes!);

  Map<String, dynamic> toJson() => {
        'courseId': courseId,
        'courseName': courseName,
        'dosage': dosage,
        'minutes': minutes,
        'reason': reason,
      };

  static AiMedicationMark? fromJson(Map<String, dynamic> json) {
    final id = (json['courseId'] as num?)?.toInt() ??
        int.tryParse(json['courseId']?.toString() ?? '');
    if (id == null) return null;
    return AiMedicationMark(
      courseId: id,
      courseName: (json['courseName'] ?? '').toString(),
      dosage: (json['dosage'] ?? '').toString(),
      minutes: (json['minutes'] as num?)?.toInt(),
      reason: (json['reason'] ?? '').toString(),
    );
  }
}

class AiResult {
  final String reply;
  final String summary;
  final List<AiSuggestion> suggestions;
  final List<AiSuggestion> possibleDiseases;
  final List<String> unmatched;
  final List<AiMedicationMark> medicationMarks;
  final String clarifyingQuestion;
  final bool isLocal;
  final String? model;
  final String? promptVersion;
  final int? latencyMs;

  const AiResult({
    required this.reply,
    this.summary = '',
    this.suggestions = const [],
    this.possibleDiseases = const [],
    this.unmatched = const [],
    this.medicationMarks = const [],
    this.clarifyingQuestion = '',
    this.isLocal = false,
    this.model,
    this.promptVersion,
    this.latencyMs,
  });

  /// Текст ответа для чата: reply + уточняющий вопрос, если он есть.
  String get displayReply {
    final base = reply.trim();
    final question = clarifyingQuestion.trim();
    if (question.isEmpty) return base;
    if (base.isEmpty) return question;
    if (base.contains(question)) return base;
    return '$base $question';
  }

  AiResult copyWith({
    String? reply,
    String? summary,
    List<AiSuggestion>? suggestions,
    List<AiSuggestion>? possibleDiseases,
    List<String>? unmatched,
    List<AiMedicationMark>? medicationMarks,
    String? clarifyingQuestion,
    bool? isLocal,
    String? model,
    String? promptVersion,
    int? latencyMs,
  }) {
    return AiResult(
      reply: reply ?? this.reply,
      summary: summary ?? this.summary,
      suggestions: suggestions ?? this.suggestions,
      possibleDiseases: possibleDiseases ?? this.possibleDiseases,
      unmatched: unmatched ?? this.unmatched,
      medicationMarks: medicationMarks ?? this.medicationMarks,
      clarifyingQuestion: clarifyingQuestion ?? this.clarifyingQuestion,
      isLocal: isLocal ?? this.isLocal,
      model: model ?? this.model,
      promptVersion: promptVersion ?? this.promptVersion,
      latencyMs: latencyMs ?? this.latencyMs,
    );
  }

  Map<String, dynamic> metaToJson() => {
        'summary': summary,
        'suggestions': suggestions.map((s) => s.toJson()).toList(),
        'possibleDiseases': possibleDiseases.map((s) => s.toJson()).toList(),
        'unmatched': unmatched,
        'medicationMarks': medicationMarks.map((m) => m.toJson()).toList(),
        'clarifyingQuestion': clarifyingQuestion,
        'isLocal': isLocal,
        'model': model,
        'promptVersion': promptVersion,
        'latencyMs': latencyMs,
      };

  static AiResult fromMetaJson(String reply, Map<String, dynamic>? meta) {
    if (meta == null) return AiResult(reply: reply);
    List<AiSuggestion> parseList(String key) {
      final raw = meta[key];
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => AiSuggestion.fromJson(Map<String, dynamic>.from(e)))
          .whereType<AiSuggestion>()
          .toList();
    }

    final unmatchedRaw = meta['unmatched'];
    final marksRaw = meta['medicationMarks'] ?? meta['medication_marks'];
    final marks = marksRaw is List
        ? marksRaw
            .whereType<Map>()
            .map(
              (e) => AiMedicationMark.fromJson(Map<String, dynamic>.from(e)),
            )
            .whereType<AiMedicationMark>()
            .toList()
        : const <AiMedicationMark>[];
    return AiResult(
      reply: reply,
      summary: (meta['summary'] ?? '').toString(),
      suggestions: parseList('suggestions'),
      possibleDiseases: parseList('possibleDiseases'),
      unmatched: unmatchedRaw is List
          ? unmatchedRaw.map((e) => e.toString()).toList()
          : const [],
      medicationMarks: marks,
      clarifyingQuestion: (meta['clarifyingQuestion'] ?? '').toString(),
      isLocal: meta['isLocal'] == true,
      model: meta['model'] as String?,
      promptVersion: meta['promptVersion'] as String?,
      latencyMs: (meta['latencyMs'] as num?)?.toInt(),
    );
  }
}
