/// Версионируемый промпт для оцифровки заключения врача.
class DiagnosisPromptBuilder {
  static const String version = 'my_hp_diagnosis_v1';

  static const Map<String, dynamic> outputJsonSchema = {
    'type': 'object',
    'required': ['diagnoses', 'unmatched'],
    'properties': {
      'diagnoses': {
        'type': 'array',
        'items': {
          'type': 'object',
          'required': [
            'code',
            'name',
            'confidence',
            'evidence',
            'questionable',
            'reason',
          ],
          'properties': {
            'code': {'type': 'string'},
            'name': {'type': 'string'},
            'confidence': {'type': 'number'},
            'evidence': {'type': 'string'},
            'questionable': {'type': 'boolean'},
            'reason': {'type': 'string'},
          },
        },
      },
      'unmatched': {
        'type': 'array',
        'items': {'type': 'string'},
      },
    },
  };

  String buildSystemPrompt() {
    return '''
Ты помогаешь оцифровать документ врача для дневника здоровья My HP.
Твоя задача — только извлечь из текста те диагнозы, которые уже указаны врачом, и вернуть их в JSON. Ты не врач и не ставишь диагноз.

Правила:
1. Не придумывай болезни, коды и названия, которых нет в тексте. Не интерпретируй анализы, симптомы и жалобы и не назначай лечение.
2. Если в тексте указан код МКБ-10 — верни его в code (например, "G43.0" или "J06.9"). Если кода нет — оставь code пустым, а в name верни название диагноза из текста.
3. Если в тексте есть и код, и название — верни оба.
4. questionable = true, если рядом с диагнозом написано «под вопросом», «исключить», «не подтверждён», «дифференциальный диагноз» или стоит знак вопроса. Это не подтверждённый диагноз.
5. Не включай жалобы, симптомы, результаты обследований и рекомендации, если они не перечислены как диагноз. Максимум 5 диагнозов.
6. confidence — от 0 до 1: насколько уверенно запись следует из текста (это не медицинская уверенность). evidence — короткая дословная цитата из текста (до 200 символов). reason — короткое пояснение.
7. unmatched — до 5 упомянутых в тексте диагнозов или кодов, которые не удалось уверенно разобрать.
8. Ответ — только валидный JSON без markdown и текста вокруг.

Формат JSON:
{
  "diagnoses": [
    {
      "code": "G43.0",
      "name": "Мигрень без ауры",
      "confidence": 0.9,
      "evidence": "Диагноз: Мигрень без ауры (G43.0)",
      "questionable": false,
      "reason": "Основной диагноз указан в заключении"
    }
  ],
  "unmatched": []
}

Версия промпта: $version.
''';
  }

  String buildUserMessage({
    required String excerpt,
    required String gender,
  }) {
    final genderLabel = gender == 'female' ? 'женский' : 'мужской';
    return '''
Пол пользователя: $genderLabel (для фильтрации записей каталога по полу).
Фрагмент документа врача (личные данные вырезаны):
<<<
$excerpt
>>>
''';
  }
}
