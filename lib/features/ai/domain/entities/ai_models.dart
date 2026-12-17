enum AiSuggestionType { activity, trauma, disease }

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

class AiResult {
  final String reply;
  final String summary;
  final List<AiSuggestion> suggestions;
  final List<AiSuggestion> possibleDiseases;
  final List<String> unmatched;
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
    this.isLocal = false,
    this.model,
    this.promptVersion,
    this.latencyMs,
  });

  AiResult copyWith({
    String? reply,
    String? summary,
    List<AiSuggestion>? suggestions,
    List<AiSuggestion>? possibleDiseases,
    List<String>? unmatched,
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
    return AiResult(
      reply: reply,
      summary: (meta['summary'] ?? '').toString(),
      suggestions: parseList('suggestions'),
      possibleDiseases: parseList('possibleDiseases'),
      unmatched: unmatchedRaw is List
          ? unmatchedRaw.map((e) => e.toString()).toList()
          : const [],
      isLocal: meta['isLocal'] == true,
      model: meta['model'] as String?,
      promptVersion: meta['promptVersion'] as String?,
      latencyMs: (meta['latencyMs'] as num?)?.toInt(),
    );
  }
}
