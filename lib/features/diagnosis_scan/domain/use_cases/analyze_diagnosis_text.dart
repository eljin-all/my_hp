import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';
import 'package:project_hp/features/ai/domain/services/catalog_retriever.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';
import 'package:project_hp/features/diagnosis_scan/domain/entities/diagnosis_analysis.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/diagnosis_catalog_resolver.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/diagnosis_prompt_builder.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/diagnosis_response_validator.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/diagnosis_text_processor.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/icd_code_parser.dart';

/// Сценарий разбора текста заключения врача:
/// локальные коды/названия + опциональный AI → проверка по каталогу → слияние.
/// При недоступном AI всегда остаётся локальный результат.
class AnalyzeDiagnosisText {
  AnalyzeDiagnosisText({
    required CatalogRetriever catalog,
    required DiagnosisPromptBuilder prompts,
    DiagnosisResponseValidator? validator,
  })  : _prompts = prompts,
        _resolver = DiagnosisCatalogResolver(catalog),
        _validator = validator ?? DiagnosisResponseValidator(catalog);

  final DiagnosisPromptBuilder _prompts;
  final DiagnosisCatalogResolver _resolver;
  final DiagnosisResponseValidator _validator;

  Future<DiagnosisAnalysis> execute({
    required String text,
    required String gender,
    required AiClient client,
    AiCancellationToken? cancellation,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return DiagnosisAnalysis.empty;

    final unmatched = <String>[];
    final local = await _localMatches(trimmed, gender, unmatched);

    bool configured = false;
    try {
      configured = await client.isConfigured();
    } catch (_) {
      configured = false;
    }
    if (!configured) {
      return DiagnosisAnalysis(
        matches: _capAndSort(local),
        unmatched: _capUnmatched(unmatched),
        usedAi: false,
        aiStatus: DiagnosisAiStatus.notConfigured,
      );
    }

    final excerpt = DiagnosisTextProcessor.buildExcerpt(trimmed);
    if (excerpt.isEmpty) {
      return DiagnosisAnalysis(
        matches: _capAndSort(local),
        unmatched: _capUnmatched(unmatched),
        usedAi: false,
        aiStatus: DiagnosisAiStatus.notConfigured,
      );
    }

    try {
      final request = AiChatRequest(
        messages: [
          AiRequestMessage(
            role: 'system',
            content: _prompts.buildSystemPrompt(),
          ),
          AiRequestMessage(
            role: 'user',
            content: _prompts.buildUserMessage(
              excerpt: excerpt,
              gender: gender,
            ),
          ),
        ],
        temperature: 0.1,
        maxTokens: 1800,
        jsonMode: true,
      );
      final content = await client.complete(
        request,
        cancellation: cancellation,
      );
      cancellation?.throwIfCancelled();
      final ai = await _validator.validate(content: content, gender: gender);
      for (final item in ai.unmatched) {
        if (!unmatched.any((u) => u.toLowerCase() == item.toLowerCase())) {
          unmatched.add(item);
        }
      }
      return DiagnosisAnalysis(
        matches: _merge(local, ai.matches),
        unmatched: _capUnmatched(unmatched),
        usedAi: true,
        aiStatus: DiagnosisAiStatus.used,
      );
    } on AiException catch (error) {
      if (error.type == AiErrorType.cancelled) rethrow;
      return DiagnosisAnalysis(
        matches: _capAndSort(local),
        unmatched: _capUnmatched(unmatched),
        usedAi: false,
        aiStatus: DiagnosisAiStatus.fallback,
      );
    } catch (_) {
      return DiagnosisAnalysis(
        matches: _capAndSort(local),
        unmatched: _capUnmatched(unmatched),
        usedAi: false,
        aiStatus: DiagnosisAiStatus.fallback,
      );
    }
  }

  Future<List<DiagnosisMatch>> _localMatches(
    String text,
    String gender,
    List<String> unmatched,
  ) async {
    final byId = <String, DiagnosisMatch>{};
    final hits = IcdCodeParser.extract(text);
    final codeByCode = <String, DiagnosisCodeHit>{};
    for (final hit in hits) {
      if (!IcdCodeParser.isDiseaseClassCode(hit.code)) continue;
      final existing = codeByCode[hit.code];
      if (existing == null || (existing.questionable && !hit.questionable)) {
        codeByCode[hit.code] = hit;
      }
    }

    final nonDiseaseCodeLines = <int>{
      for (final hit in hits)
        if (!IcdCodeParser.isDiseaseClassCode(hit.code)) hit.lineIndex,
    };
    final unmatchedCodes = <String>[];
    final resolvedCandidates = <({DiagnosisCodeHit hit, Disease disease})>[];
    for (final hit in codeByCode.values) {
      final disease = await _resolver.resolveByCode(hit.code, gender);
      if (disease == null) {
        if (!unmatchedCodes.contains(hit.code)) unmatchedCodes.add(hit.code);
        continue;
      }
      resolvedCandidates.add((hit: hit, disease: disease));
    }

    final coveredCandidateIndexes = <int>{};
    final segments = DiagnosisTextProcessor.extractSegments(text);
    for (final segment in segments) {
      if (byId.length >= DiagnosisResponseValidator.maxMatches) break;
      final segmentLines = segment.lineIndexes.toSet();
      final hitIndexes = <int>[];
      for (var i = 0; i < resolvedCandidates.length; i++) {
        if (segmentLines.contains(resolvedCandidates[i].hit.lineIndex)) {
          hitIndexes.add(i);
        }
      }

      // Один и тот же диагноз мог встретиться в коде несколько раз на этих
      // строках — выбираем подтверждённое вхождение.
      final uniqueDiseases = <String, int>{};
      for (final index in hitIndexes) {
        final candidate = resolvedCandidates[index];
        final existingIndex = uniqueDiseases[candidate.disease.id];
        if (existingIndex == null ||
            (resolvedCandidates[existingIndex].hit.questionable &&
                !candidate.hit.questionable)) {
          uniqueDiseases[candidate.disease.id] = index;
        }
      }

      if (uniqueDiseases.length > 1) {
        // На одних строках несколько разных кодов — доверяем им, а не
        // склеенному названию.
        for (final index in hitIndexes) {
          final candidate = resolvedCandidates[index];
          _mergeMatch(
            byId,
            _codeMatch(candidate.hit, candidate.disease),
          );
          coveredCandidateIndexes.add(index);
        }
        continue;
      }

      DiagnosisMatch? codeMatch;
      if (uniqueDiseases.length == 1) {
        final chosenIndex = uniqueDiseases.values.first;
        final candidate = resolvedCandidates[chosenIndex];
        codeMatch = _codeMatch(candidate.hit, candidate.disease);
        coveredCandidateIndexes.addAll(hitIndexes);
      }

      if (segmentLines.any(nonDiseaseCodeLines.contains)) {
        // В строке код симптома/травмы/фактора — название не превращаем
        // в болезнь.
        if (codeMatch != null) {
          _mergeMatch(
            byId,
            codeMatch.copyWith(
              questionable: codeMatch.questionable || segment.questionable,
            ),
          );
        }
        continue;
      }

      final nameDisease = await _resolver.resolveByName(segment.text, gender);

      if (codeMatch == null) {
        if (nameDisease == null) continue;
        _mergeMatch(
          byId,
          DiagnosisMatch(
            disease: nameDisease,
            confidence: segment.questionable ? 0.6 : 0.7,
            evidence: segment.sourceLine,
            reason: segment.questionable
                ? 'Название указано под вопросом или в исключении'
                : 'Название болезни найдено в тексте',
            questionable: segment.questionable,
            fromLocal: true,
          ),
        );
        continue;
      }

      if (nameDisease == null || nameDisease.id == codeMatch.id) {
        _mergeMatch(
          byId,
          codeMatch.copyWith(
            questionable: codeMatch.questionable || segment.questionable,
          ),
        );
        continue;
      }

      if (_isMoreSpecific(nameDisease.id, codeMatch.id)) {
        _mergeMatch(
          byId,
          DiagnosisMatch(
            disease: nameDisease,
            confidence: segment.questionable ? 0.65 : 0.85,
            evidence: segment.sourceLine,
            reason: segment.questionable
                ? 'Название указано под вопросом или в исключении'
                : 'Название болезни найдено в тексте',
            questionable: segment.questionable || codeMatch.questionable,
            fromLocal: true,
          ),
        );
        continue;
      }
      if (_isMoreSpecific(codeMatch.id, nameDisease.id)) {
        _mergeMatch(
          byId,
          codeMatch.copyWith(
            questionable: codeMatch.questionable || segment.questionable,
          ),
        );
        continue;
      }

      // Код и название указывают на разные болезни. Если название болезни из
      // кода вообще не встречается в строке, вероятна OCR-ошибка в коде —
      // доверяем названию.
      final codeMentionedInText = DiagnosisCatalogResolver.nameMatchesSegment(
        segment.text,
        codeMatch.disease.name,
      );
      if (!codeMentionedInText) {
        _mergeMatch(
          byId,
          DiagnosisMatch(
            disease: nameDisease,
            confidence: segment.questionable ? 0.65 : 0.8,
            evidence: segment.sourceLine,
            reason: segment.questionable
                ? 'Название указано под вопросом или в исключении'
                : 'Название болезни найдено в тексте, код распознан неуверенно',
            questionable: segment.questionable,
            fromLocal: true,
          ),
        );
      } else {
        _mergeMatch(
          byId,
          codeMatch.copyWith(
            questionable: codeMatch.questionable || segment.questionable,
          ),
        );
      }
    }

    // Коды, не попавшие ни в один текстовый блок (например, отдельная
    // строка «Код по МКБ-10: G43.0»).
    for (var i = 0; i < resolvedCandidates.length; i++) {
      if (coveredCandidateIndexes.contains(i)) continue;
      final candidate = resolvedCandidates[i];
      _mergeMatch(
        byId,
        _codeMatch(candidate.hit, candidate.disease),
      );
    }

    for (final code in unmatchedCodes) {
      if (!unmatched.any((u) => u.toLowerCase() == code.toLowerCase())) {
        unmatched.add(code);
      }
    }
    return byId.values.toList();
  }

  static DiagnosisMatch _codeMatch(DiagnosisCodeHit hit, Disease disease) {
    return DiagnosisMatch(
      disease: disease,
      confidence: hit.questionable ? 0.75 : 0.95,
      evidence: hit.line,
      reason: hit.questionable
          ? 'Код МКБ-10 указан под вопросом или в исключении'
          : 'Код МКБ-10 найден в тексте',
      questionable: hit.questionable,
      fromLocal: true,
    );
  }

  static bool _isMoreSpecific(String specificId, String genericId) {
    final specific = _baseCode(specificId);
    final generic = _baseCode(genericId);
    return specific != generic && specific.startsWith('$generic.');
  }

  List<DiagnosisMatch> _merge(
    List<DiagnosisMatch> local,
    List<DiagnosisMatch> ai,
  ) {
    final byId = {for (final match in local) match.id: match};
    for (final match in ai) {
      _mergeMatch(byId, match);
    }
    return _capAndSort(byId.values.toList());
  }

  /// Добавляет совпадение, не показывая одновременно общий и уточнённый код
  /// (например, `G43` и `G43.0`), и объединяет признаки из локального
  /// разбора и AI.
  static void _mergeMatch(
    Map<String, DiagnosisMatch> byId,
    DiagnosisMatch match,
  ) {
    final newBase = _baseCode(match.id);
    final moreSpecificKeys = byId.keys
        .where((id) => _baseCode(id).startsWith('$newBase.'))
        .toList();
    if (moreSpecificKeys.isNotEmpty) {
      if (match.questionable) {
        for (final key in moreSpecificKeys) {
          final existing = byId[key]!;
          if (!existing.questionable) {
            byId[key] = existing.copyWith(questionable: true);
          }
        }
      }
      return;
    }

    final genericKeys = byId.keys
        .where((id) => newBase.startsWith('${_baseCode(id)}.'))
        .toList();
    for (final key in genericKeys) {
      final existing = byId.remove(key)!;
      match = DiagnosisMatch(
        disease: match.disease,
        confidence: match.confidence > existing.confidence
            ? match.confidence
            : existing.confidence,
        evidence: match.evidence.isNotEmpty ? match.evidence : existing.evidence,
        reason: match.reason.isNotEmpty ? match.reason : existing.reason,
        questionable: existing.questionable || match.questionable,
        fromAi: existing.fromAi || match.fromAi,
        fromLocal: existing.fromLocal || match.fromLocal,
      );
    }

    final existing = byId[match.id];
    if (existing == null) {
      byId[match.id] = match;
      return;
    }
    byId[match.id] = DiagnosisMatch(
      disease: existing.disease,
      confidence: match.confidence > existing.confidence
          ? match.confidence
          : existing.confidence,
      evidence: match.evidence.isNotEmpty ? match.evidence : existing.evidence,
      reason: match.reason.isNotEmpty ? match.reason : existing.reason,
      questionable: existing.questionable || match.questionable,
      fromAi: existing.fromAi || match.fromAi,
      fromLocal: existing.fromLocal || match.fromLocal,
    );
  }

  static String _baseCode(String id) {
    return id.replaceFirst(RegExp(r'_[fmFM]$'), '');
  }

  static List<DiagnosisMatch> _capAndSort(List<DiagnosisMatch> matches) {
    final list = [...matches]..sort((a, b) {
        if (a.questionable != b.questionable) return a.questionable ? 1 : -1;
        final byConfidence = b.confidence.compareTo(a.confidence);
        if (byConfidence != 0) return byConfidence;
        return a.id.compareTo(b.id);
      });
    return list.take(DiagnosisResponseValidator.maxMatches).toList();
  }

  static List<String> _capUnmatched(List<String> values) {
    final result = <String>[];
    final seen = <String>{};
    for (final value in values) {
      final cleaned = value.trim();
      if (cleaned.isEmpty) continue;
      if (!seen.add(cleaned.toLowerCase())) continue;
      result.add(cleaned);
      if (result.length >= DiagnosisResponseValidator.maxUnmatched) break;
    }
    return result;
  }
}
