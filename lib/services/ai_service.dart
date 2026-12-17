import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/ai_config.dart';
import '../models/ai_models.dart';
import '../models/diary_entry.dart';
import '../models/disease.dart';
import '../services/catalog_matcher.dart';
import '../services/hp_service.dart';
import '../services/safety_service.dart';
import '../state/health_state.dart';

class AiServiceException implements Exception {
  final String message;
  const AiServiceException(this.message);

  @override
  String toString() => message;
}

class AiService {
  Future<AiResult> suggest({
    required String text,
    required HealthState health,
    required List<DiaryEntry> diary,
  }) async {
    if (!AiConfig.isConfigured) {
      throw const AiServiceException(
        'AI не настроен. Вставь ключ OpenCode Go в lib/config/ai_secrets.dart.',
      );
    }

    final candidates = CatalogMatcher.find(
      text: text,
      diseases: health.allDiseases,
      traumas: health.allTraumas,
      activities: health.allActivities,
    );

    final body = <String, dynamic>{
      'model': AiConfig.model,
      'messages': [
        {
          'role': 'system',
          'content': _systemPrompt(
            health: health,
            diary: diary,
            candidates: candidates,
          ),
        },
        {'role': 'user', 'content': text.trim()},
      ],
      'temperature': 0.2,
      // У reasoning-моделей часть лимита уходит на reasoning_content.
      // 4000 оставляет достаточно места для самого JSON-ответа.
      'max_tokens': 4000,
      'response_format': {'type': 'json_object'},
    };

    final response = await _post(body);
    final content = _extractContent(response);
    final parsed = _extractJson(content);

    return _parseResult(
      parsed,
      candidates,
      health.allDiseases,
      text: text,
    );
  }

  AiResult localResult({
    required String text,
    required HealthState health,
  }) {
    final suggestions = CatalogMatcher.localSuggestions(
      text: text,
      diseases: health.allDiseases,
      traumas: health.allTraumas,
      activities: health.allActivities,
    );
    if (suggestions.isEmpty) {
      return const AiResult(
        reply: 'Пока не нашёл подходящих записей в справочнике. '
            'Попробуй описать подробнее или добавь запись вручную.',
        isLocal: true,
      );
    }
    return AiResult(
      reply: 'AI сейчас недоступен, но по справочнику нашлось вот это. '
          'Проверь и добавь только то, что подходит.',
      suggestions: suggestions,
      isLocal: true,
    );
  }

  Future<http.Response> _post(
    Map<String, dynamic> body, {
    bool allowFormatRetry = true,
  }) async {
    final uri = Uri.parse('${AiConfig.baseUrl}/chat/completions');
    try {
      final response = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer ${AiConfig.apiKey}',
              'Content-Type': 'application/json',
              'User-Agent': AiConfig.userAgent,
              'x-opencode-session': AiConfig.sessionId,
            },
            body: jsonEncode(body),
          )
          .timeout(AiConfig.timeout);

      if (response.statusCode == 200) return response;

      // Некоторые модели не принимают response_format — пробуем без него.
      if (response.statusCode == 400 &&
          allowFormatRetry &&
          body.containsKey('response_format')) {
        final retryBody = Map<String, dynamic>.from(body)
          ..remove('response_format');
        return await _post(retryBody, allowFormatRetry: false);
      }

      if (response.statusCode == 401) {
        throw const AiServiceException(
          'OpenCode Go не принял ключ. Проверь ключ в ai_secrets.dart.',
        );
      }
      if (response.statusCode == 403) {
        throw const AiServiceException(
          'Ключ не покрыт подпиской OpenCode Go или закончился лимит.',
        );
      }
      if (response.statusCode == 429) {
        throw const AiServiceException(
          'Лимит запросов исчерпан. Попробуй позже или смени модель.',
        );
      }
      throw AiServiceException(
        'AI ответил ошибкой ${response.statusCode}. '
        'Можно попробовать ещё раз.',
      );
    } on TimeoutException {
      throw const AiServiceException(
        'AI не ответил за 30 секунд. Проверь интернет и попробуй снова.',
      );
    } on AiServiceException {
      rethrow;
    } catch (error) {
      throw AiServiceException('Не удалось связаться с AI: $error');
    }
  }

  String _extractContent(http.Response response) {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const AiServiceException('Неожиданный формат ответа AI.');
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiServiceException('AI вернул пустой ответ.');
    }
    final message = (choices.first as Map<String, dynamic>)['message'];
    if (message is! Map<String, dynamic>) {
      throw const AiServiceException('AI вернул пустой ответ.');
    }
    final content = message['content'];
    if (content is String && content.trim().isNotEmpty) return content;
    throw const AiServiceException('AI не вернул текст ответа.');
  }

  Map<String, dynamic> _extractJson(String content) {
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
      throw const AiServiceException('AI вернул ответ не в JSON.');
    }
    try {
      final decoded = jsonDecode(text.substring(start, end + 1));
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Ниже отдадим понятную ошибку.
    }
    throw const AiServiceException('Не получилось разобрать ответ AI.');
  }

  AiResult _parseResult(
    Map<String, dynamic> json,
    CatalogCandidates candidates,
    List<Disease> allDiseases, {
    required String text,
  }) {
    final diseaseById = {
      for (final disease in candidates.diseases) disease.id: disease,
    };
    final traumaById = {
      for (final trauma in candidates.traumas)
        trauma['id'].toString(): trauma,
    };
    final activityById = {
      for (final activity in candidates.activities)
        activity['id'].toString(): activity,
    };

    final suggestions = <AiSuggestion>[];
    final rawSuggestions = json['suggestions'];
    if (rawSuggestions is List) {
      for (final raw in rawSuggestions) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final type = _typeFromString(item['type'] as String?);
        if (type == null) continue;
        final id = (item['id'] ?? '').toString().trim();
        if (id.isEmpty) continue;

        AiSuggestion? suggestion;
        switch (type) {
          case AiSuggestionType.disease:
            final disease = diseaseById[id];
            if (disease == null) continue;
            final scale = HpService.diseaseScale(disease);
            suggestion = AiSuggestion(
              type: type,
              id: disease.id,
              name: disease.name,
              param: _param(item['param'], scale.min, scale.max),
              confidence: _confidence(item['confidence']),
              reason: (item['reason'] as String? ?? '').trim(),
            );
            break;
          case AiSuggestionType.trauma:
            final trauma = traumaById[id];
            if (trauma == null) continue;
            final scale = HpService.traumaScale(trauma);
            suggestion = AiSuggestion(
              type: type,
              id: id,
              name: trauma['name'] as String,
              param: _param(item['param'], scale.min, scale.max),
              confidence: _confidence(item['confidence']),
              reason: (item['reason'] as String? ?? '').trim(),
            );
            break;
          case AiSuggestionType.activity:
            final activity = activityById[id];
            if (activity == null) continue;
            final scale = HpService.activityScale(activity);
            suggestion = AiSuggestion(
              type: type,
              id: id,
              name: activity['name'] as String,
              param: _param(item['param'], scale.min, scale.max),
              confidence: _confidence(item['confidence']),
              reason: (item['reason'] as String? ?? '').trim(),
            );
            break;
        }
        suggestions.add(suggestion);
      }
    }

    final possibleDiseases = <AiSuggestion>[];
    final possibleDamageLimit = _possibleHpLimit(text);
    final rawPossible = json['possible_diseases'];
    if (rawPossible is List) {
      for (final raw in rawPossible) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final disease = CatalogMatcher.resolveDisease(
          code: (item['code'] ?? '').toString(),
          name: (item['name'] ?? '').toString(),
          diseases: allDiseases,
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
        if (damage > possibleDamageLimit) continue;
        possibleDiseases.add(
          AiSuggestion(
            type: AiSuggestionType.disease,
            id: disease.id,
            name: disease.name,
            param: param,
            confidence: _confidence(item['confidence']),
            reason: (item['reason'] as String? ?? '').trim(),
            isPossible: true,
          ),
        );
        if (possibleDiseases.length >= 3) break;
      }
    }

    final unmatched = <String>[];
    final rawUnmatched = json['unmatched'];
    if (rawUnmatched is List) {
      for (final item in rawUnmatched) {
        if (item is String && item.trim().isNotEmpty) {
          unmatched.add(item.trim());
        }
      }
    }

    return AiResult(
      reply: (json['reply'] as String? ?? '').trim().isEmpty
          ? 'Вот что можно добавить в дневник.'
          : (json['reply'] as String).trim(),
      summary: (json['summary'] as String? ?? '').trim(),
      suggestions: suggestions,
      possibleDiseases: possibleDiseases,
      unmatched: unmatched,
    );
  }

  /// Максимальный урон по HP для «возможной болезни» при минимальной силе.
  /// Для одного лёгкого симптома без красных флагов — 10 HP, для более
  /// сложной картины — 20 HP; при красных флагах ограничения нет.
  double _possibleHpLimit(String text) {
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
    return parsed.clamp(min.toDouble(), max.toDouble());
  }

  double _confidence(dynamic value) {
    final parsed = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '') ?? 0.5;
    return parsed.clamp(0.0, 1.0);
  }

  String _systemPrompt({
    required HealthState health,
    required List<DiaryEntry> diary,
    required CatalogCandidates candidates,
  }) {
    final diseaseCatalog = candidates.diseases
        .map((d) => {
              'id': d.id,
              'name': d.name,
              'hp': d.hp,
              'system': d.system,
            })
        .toList();
    final traumaCatalog = candidates.traumas
        .map((t) => {
              'id': t['id'],
              'name': t['name'],
              'minus_hp': t['minus_hp'],
              'scale_type': t['scale_type'],
              'system': t['system'],
            })
        .toList();
    final activityCatalog = candidates.activities
        .map((a) => {
              'id': a['id'],
              'name': a['name'],
              'hp': a['hp'],
            })
        .toList();

    final selected = <String>[
      ...health.selectedDiseases.map((d) => 'болезнь: ${d.name}'),
      ...health.selectedTraumas.map((t) => 'симптом: ${t['name']}'),
      ...health.selectedActivities.map((a) => 'активность: ${a['name']}'),
    ];

    final recentDiary = diary.take(3).map((entry) {
      return '${entry.date.day}.${entry.date.month}: '
          'настроение ${entry.mood}/5, энергия ${entry.energy}/5, '
          'сон ${entry.sleepHours.toStringAsFixed(1)} ч, '
          'заметка: "${entry.note}"';
    }).toList();

    final user = health.user;
    final userContext = user == null
        ? 'профиль не заполнен'
        : '${user.gender == 'female' ? 'женщина' : 'мужчина'}, '
            '${user.age} лет, рост ${user.height.toStringAsFixed(0)} см, '
            'вес ${user.weight.toStringAsFixed(1)} кг, '
            'ИМТ ${user.bmi.toStringAsFixed(1)}';

    return '''
Ты — встроенный ассистент дневника здоровья My HP. Твоя задача — превратить свободное описание пользователя в аккуратные предложения записей из каталога.

Главные правила:
1. Не ставь диагнозы, не назначай лечение, не давай медицинских рекомендаций.
2. В suggestions предлагай ТОЛЬКО записи из каталога ниже. Не выдумывай id, названия и болезни.
3. Симптомы и жалобы ("болит голова", "ушиб", "ожог") — это type "trauma", а НЕ disease.
4. В suggestions болезнь предлагай только если пользователь явно говорит, что она диагностирована, или называет её как факт. Если сомневаешься — не предлагай болезнь в suggestions.
5. Если пользователь описывает симптомы или жалобы без подтверждённого диагноза, в possible_diseases предложи до 3 наиболее вероятных болезней из МКБ-10: code (код МКБ-10, например "G43"), name (название болезни на русском, близкое к МКБ-10), param (всегда 1), confidence (0–1), reason (коротко, почему подходит). Это только предположения, а не диагноз: не утверждай, что болезнь точно есть. Указывай только настоящие болезни (классы A–Q и U), не симптомы R, не травмы S–T, не внешние причины V–Y и не факторы Z. Выбирай в первую очередь распространённые состояния; при одном лёгком симптоме без красных флагов (боль в груди, одышка, потеря сознания, судороги, высокая температура и т.п.) не предлагай тяжёлые, редкие и жизнеугрожающие болезни — ограничься распространёнными нетяжёлыми состояниями (например, при головной боли без тревожных признаков уместны мигрень или головная боль напряжения). Тяжёлые и жизнеугрожающие гипотезы допустимы только при явных красных флагах или нескольких выраженных симптомах. Если симптомов нет, есть подтверждённый диагноз или нет разумных гипотез — верни пустой массив. Не дублируй болезни из suggestions.
6. Не предлагай активность, если пользователь говорит, что не делал её или не может делать.
7. Если ничего подходящего нет — верни пустой suggestions и объясни в reply.
8. reply — короткий дружелюбный текст на русском, 1–2 предложения. Если possible_diseases не пуст, напомни, что это не диагноз и стоит обсудить с врачом.
9. Ответ — ТОЛЬКО валидный JSON, без markdown и лишнего текста.

Формат JSON:
{
  "reply": "короткий ответ пользователю",
  "summary": "очень короткая суть записи",
  "suggestions": [
    {
      "type": "activity | trauma | disease",
      "id": "id из каталога",
      "param": 3,
      "confidence": 0.85,
      "reason": "почему предложено"
    }
  ],
  "possible_diseases": [
    {
      "code": "G43",
      "name": "Мигрень",
      "param": 1,
      "confidence": 0.6,
      "reason": "почему это возможная причина симптомов"
    }
  ],
  "unmatched": ["что не нашлось в каталоге"]
}

Параметры:
- activity.param — сколько раз в неделю, от 1 до 7.
- trauma.param — интенсивность от 1 до 10; для oral_cavity — количество зубов от 1 до 32; если scale_type = 0, param = 1.
- disease.param — стадия/степень: онкология 1–5, кожа/нервная система 1–3, полость рта 1–32, остальные 1–5.

Контекст пользователя:
$userContext
HP: ${health.currentHp}/${health.maxHp}
Уже в дневнике: ${selected.isEmpty ? 'пока ничего' : selected.join('; ')}
Последние записи дневника: ${recentDiary.isEmpty ? 'нет' : recentDiary.join(' | ')}

Каталог активностей:
${jsonEncode(activityCatalog)}

Каталог симптомов и травм:
${jsonEncode(traumaCatalog)}

Каталог болезней (только эти id можно предлагать):
${jsonEncode(diseaseCatalog)}
''';
  }
}
