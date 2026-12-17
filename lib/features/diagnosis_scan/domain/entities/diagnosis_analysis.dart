import 'package:project_hp/features/catalog/domain/entities/disease.dart';

/// Откуда пришло совпадение и насколько можно доверять извлечению.
enum DiagnosisAiStatus {
  /// AI ответил, результат проверен по каталогу.
  used,

  /// AI не настроен — сработал локальный разбор текста.
  notConfigured,

  /// AI был настроен, но запрос не удался — показан локальный результат.
  fallback,
}

class DiagnosisMatch {
  final Disease disease;
  final double confidence;
  final String evidence;
  final String reason;
  final bool questionable;
  final bool fromAi;
  final bool fromLocal;

  const DiagnosisMatch({
    required this.disease,
    required this.confidence,
    this.evidence = '',
    this.reason = '',
    this.questionable = false,
    this.fromAi = false,
    this.fromLocal = false,
  });

  String get id => disease.id;
  String get code => disease.id;
  String get name => disease.name;

  DiagnosisMatch copyWith({
    Disease? disease,
    double? confidence,
    String? evidence,
    String? reason,
    bool? questionable,
    bool? fromAi,
    bool? fromLocal,
  }) {
    return DiagnosisMatch(
      disease: disease ?? this.disease,
      confidence: confidence ?? this.confidence,
      evidence: evidence ?? this.evidence,
      reason: reason ?? this.reason,
      questionable: questionable ?? this.questionable,
      fromAi: fromAi ?? this.fromAi,
      fromLocal: fromLocal ?? this.fromLocal,
    );
  }
}

class DiagnosisAnalysis {
  final List<DiagnosisMatch> matches;
  final List<String> unmatched;
  final bool usedAi;
  final DiagnosisAiStatus aiStatus;

  const DiagnosisAnalysis({
    required this.matches,
    this.unmatched = const [],
    this.usedAi = false,
    this.aiStatus = DiagnosisAiStatus.notConfigured,
  });

  static const empty = DiagnosisAnalysis(
    matches: [],
    aiStatus: DiagnosisAiStatus.notConfigured,
  );

  bool get isEmpty => matches.isEmpty;

  List<DiagnosisMatch> get confirmed =>
      matches.where((match) => !match.questionable).toList();

  List<DiagnosisMatch> get questionable =>
      matches.where((match) => match.questionable).toList();
}
