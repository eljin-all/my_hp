import 'package:project_hp/features/weekly_summary/domain/entities/weekly_summary.dart';

class WeeklySummaryPromptBuilder {
  static const String version = 'my_hp_weekly_summary_v1';

  static const Map<String, dynamic> outputJsonSchema = {
    'type': 'object',
    'required': ['title', 'summary', 'highlights', 'plan'],
    'properties': {
      'title': {'type': 'string'},
      'summary': {'type': 'string'},
      'highlights': {
        'type': 'array',
        'items': {'type': 'string'},
      },
      'plan': {
        'type': 'array',
        'items': {
          'type': 'object',
          'required': ['title', 'target_days'],
          'properties': {
            'title': {'type': 'string'},
            'target_days': {'type': 'integer'},
          },
        },
      },
    },
  };

  String buildSystemPrompt() {
    return '''
Ты помогаешь подвести мягкие итоги недели в дневнике здоровья My HP и составить простой план на следующую неделю.
Ты не врач: не ставь диагнозы, не назначай лечение и не меняй препараты. Только описывай изменения по данным и предлагай нейтральные полезные привычки.

Правила:
1. Опирайся только на переданные данные, не придумывай цифры и события.
2. summary — 2–4 предложения на русском (до 700 символов): что изменилось за неделю, какие активности возвращали HP, на что обратить внимание. Без давления и обвинений.
3. highlights — от 1 до 4 коротких пунктов (до 140 символов) по данным.
4. plan — от 2 до 5 пунктов плана на следующую неделю: короткий заголовок (до 50 символов, например «Спать 7–8 часов», «Гулять 20–30 минут», «Пить воду в течение дня») и target_days (целое от 1 до 7). План должен быть выполнимым и позитивным, без медицинских назначений и без лекарств.
5. Если данных мало — так и скажи и предложи простой стартовый план.
6. title — короткий заголовок до 60 символов.
7. Ответ — только валидный JSON без markdown и текста вокруг.

Формат JSON:
{
  "title": "Итоги недели",
  "summary": "краткий текст итогов",
  "highlights": ["пункт 1", "пункт 2"],
  "plan": [
    {"title": "Спать 7–8 часов", "target_days": 7},
    {"title": "Гулять 20–30 минут", "target_days": 4}
  ]
}

Версия промпта: $version.
''';
  }

  String buildUserMessage(WeeklySummaryInput input) {
    final report = input.report;
    String fmt(double? value, {int decimals = 1}) {
      if (value == null) return 'нет данных';
      return value.toStringAsFixed(decimals).replaceAll('.', ',');
    }

    String delta(double? value, {String unit = '', int decimals = 1}) {
      if (value == null) return 'нет сравнения';
      final abs = value.abs().toStringAsFixed(decimals).replaceAll('.', ',');
      final sign = value > 0.05 ? '+' : (value < -0.05 ? '−' : '');
      final text = sign.isEmpty ? abs : '$sign$abs';
      return '$text$unit';
    }

    final buffer = StringBuffer()
      ..writeln('Неделя: ${formatPlanDate(input.from)} — '
          '${formatPlanDate(input.to)}.')
      ..writeln('Записей дневника: ${input.diaryCount}, '
          'замеров HP: ${input.hpRecordsCount}.')
      ..writeln(
        'Настроение: среднее ${fmt(report.mood.average)} из 5, '
        'изменение к прошлой неделе ${delta(report.mood.delta)}.',
      )
      ..writeln(
        'Энергия: среднее ${fmt(report.energy.average)} из 5, '
        'изменение ${delta(report.energy.delta)}.',
      )
      ..writeln(
        'Сон: среднее ${fmt(report.sleep.average)} ч, '
        'изменение ${delta(report.sleep.delta, unit: ' ч')}.',
      )
      ..writeln(
        'HP: среднее ${fmt(report.hp.average, decimals: 0)}, '
        'изменение ${delta(report.hp.delta, decimals: 0)}'
        '${input.hpChange == null ? '' : ', за неделю ${input.hpChange! >= 0 ? '+' : ''}${input.hpChange}'}.',
      );
    if (report.insights.isEmpty) {
      buffer.writeln('Наблюдения: пока нет устойчивых закономерностей.');
    } else {
      buffer.writeln('Наблюдения:');
      for (final insight in report.insights) {
        buffer.writeln('- ${insight.title}: ${insight.text}');
      }
    }
    if (input.activities.isEmpty) {
      buffer.writeln('Выбранные активности и их вклад в HP: нет.');
    } else {
      buffer.writeln('Выбранные активности и их вклад в HP:');
      for (final impact in input.activities) {
        buffer.writeln(
          '- ${impact.activity.name}: +${impact.weeklyGain} HP/нед '
          'при частоте ${impact.param.round()}/7, '
          'упоминаний в дневнике: ${impact.mentions}.',
        );
      }
    }
    return buffer.toString().trim();
  }
}
