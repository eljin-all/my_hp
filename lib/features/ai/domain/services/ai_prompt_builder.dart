import 'dart:convert';

import 'package:project_hp/features/ai/domain/entities/ai_context.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';

/// Версионируемые системные промпты AI-ассистента.
///
/// При изменении правил/формата поднимайте [version] и прогоняйте
/// eval-тесты в `test/ai_eval_test.dart`.
class AiPromptBuilder {
  static const String version = 'my_hp_assistant_v5';

  static const Map<String, dynamic> outputJsonSchema = {
    'type': 'object',
    'required': ['reply', 'summary', 'suggestions', 'possible_diseases', 'unmatched'],
    'properties': {
      'reply': {'type': 'string'},
      'summary': {'type': 'string'},
      'suggestions': {
        'type': 'array',
        'items': {
          'type': 'object',
          'required': ['type', 'id', 'param', 'confidence', 'reason'],
          'properties': {
            'type': {'enum': ['activity', 'trauma', 'disease']},
            'id': {'type': 'string'},
            'param': {'type': 'number'},
            'confidence': {'type': 'number'},
            'reason': {'type': 'string'},
          },
        },
      },
      'possible_diseases': {
        'type': 'array',
        'items': {
          'type': 'object',
          'required': ['code', 'name', 'param', 'confidence', 'reason'],
          'properties': {
            'code': {'type': 'string'},
            'name': {'type': 'string'},
            'param': {'type': 'number'},
            'confidence': {'type': 'number'},
            'reason': {'type': 'string'},
          },
        },
      },
      'unmatched': {
        'type': 'array',
        'items': {'type': 'string'},
      },
      'clarifying_question': {'type': 'string'},
      'medication_marks': {
        'type': 'array',
        'items': {
          'type': 'object',
          'required': ['course_id', 'time', 'reason'],
          'properties': {
            'course_id': {'type': 'integer'},
            'time': {'type': 'string'},
            'reason': {'type': 'string'},
          },
        },
      },
    },
  };

  String buildSystemPrompt(
    AiContext context, {
    AiResponseMode mode = AiResponseMode.brief,
  }) {
    final candidates = context.candidates;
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
              'id': t.id,
              'name': t.name,
              'minus_hp': t.minusHp,
              'scale_type': t.scaleType,
              'system': t.system,
            })
        .toList();
    final activityCatalog = candidates.activities
        .map((a) => {
              'id': a.id,
              'name': a.name,
              'hp': a.hp,
            })
        .toList();
    final medicationCatalog = context.medicationCourses
        .map((course) => {
              'course_id': course.id,
              'name': course.name,
              'dosage': course.dosage,
              'times': course.timeLabels,
            })
        .toList();

    final userContext = context.user?.summary ?? 'профиль не заполнен';
    final modeInstruction = switch (mode) {
      AiResponseMode.brief =>
        'Режим ответа: кратко. reply — одно короткое предложение (до 180 символов).',
      AiResponseMode.detailed =>
        'Режим ответа: подробно. reply — 2–4 предложения: можно коротко пояснить наблюдения, вопросы и что можно сделать; без диагнозов и лечения.',
      AiResponseMode.recordsOnly =>
        'Режим ответа: только записи. reply — пустая строка или одно короткое техническое предложение без пояснений; основной ответ — suggestions, possible_diseases, medication_marks.',
    };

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
8. reply — короткий дружелюбный текст на русском. Если possible_diseases не пуст, напомни, что это не диагноз и стоит обсудить с врачом.
9. Ты не назначаешь и не меняешь лекарства и не рекомендуешь начинать или отменять препараты. Если пользователь пишет, что принял лекарство из списка активных курсов, можешь предложить отметить приём в medication_marks: course_id (только из списка ниже), time (время из расписания курса, если понятно, иначе пустая строка), reason (коротко, почему). Не придумывай препараты и не предлагай лекарства, которых нет в списке активных курсов. Если пользователь не упоминает приём лекарства — верни пустой массив medication_marks.
10. Ты видишь предыдущие сообщения пользователя и ассистента в этом диалоге. Учитывай их: если пользователь уточняет или ссылается на прошлое («ещё», «а это?», «добавь») — опирайся на историю и не повторяй уже предложенные записи без необходимости. Если пользователь просто задаёт вопрос — ответь в reply, suggestions может быть пустым.
11. Если пользователь описывает симптом или жалобу, но не хватает важных деталей (сколько длится боль, какая температура, где локализуется, есть ли другие симптомы) — задай ОДИН короткий уточняющий вопрос в clarifying_question («Сколько длится боль?», «Какая была температура?»). Если данных достаточно или вопрос не про симптомы — clarifying_question должна быть пустой строкой. Не повторяй вопрос, который уже задавал в истории.
12. $modeInstruction
13. Ответ — ТОЛЬКО валидный JSON, без markdown и лишнего текста.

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
  "unmatched": ["что не нашлось в каталоге"],
  "clarifying_question": "",
  "medication_marks": [
    {
      "course_id": 1,
      "time": "08:00",
      "reason": "пользователь написал, что принял препарат"
    }
  ]
}

Параметры:
- activity.param — сколько раз в неделю, от 1 до 7.
- trauma.param — интенсивность от 1 до 10; для oral_cavity — количество зубов от 1 до 32; если scale_type = 0, param = 1.
- disease.param — стадия/степень: онкология 1–5, кожа/нервная система 1–3, полость рта 1–32, остальные 1–5.

Контекст пользователя:
$userContext
HP: ${context.currentHp}/${context.maxHp}
Уже в дневнике: ${context.selectedSummary}
Последние записи дневника: ${context.recentDiarySummary}

Каталог активностей:
${jsonEncode(activityCatalog)}

Каталог симптомов и травм:
${jsonEncode(traumaCatalog)}

Каталог болезней (только эти id можно предлагать):
${jsonEncode(diseaseCatalog)}

Активные курсы лекарств (только эти course_id можно использовать в medication_marks):
${jsonEncode(medicationCatalog)}
''';
  }
}
