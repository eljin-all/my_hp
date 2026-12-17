import 'package:project_hp/features/weekly_summary/domain/entities/weekly_summary.dart';

class WeeklySummaryComposer {
  static WeeklySummaryResult local(
    WeeklySummaryInput input, {
    WeeklySummaryAiStatus aiStatus = WeeklySummaryAiStatus.notConfigured,
  }) {
    final report = input.report;
    final firstActivity =
        input.activities.isEmpty ? null : input.activities.first.activity.name;
    final plan = defaultWeeklyPlan(activityName: firstActivity);

    if (!input.hasAnyData) {
      return WeeklySummaryResult(
        title: 'Итоги недели',
        text: 'За эту неделю пока мало данных для выводов. Начните с '
            'простого плана на следующую неделю — отметки помогут увидеть '
            'динамику.',
        highlights: const [
          'Добавьте 2–3 записи дневника, чтобы сводка стала точнее.',
          'Отмечайте выполнение плана по дням — это помогает без давления.',
        ],
        plan: plan,
        usedAi: false,
        aiStatus: aiStatus,
        generatedAt: input.generatedAt,
      );
    }

    final parts = <String>[];
    parts.add(
      'За неделю: записей дневника — ${input.diaryCount}, '
      'замеров HP — ${input.hpRecordsCount}.',
    );
    final averages = <String>[];
    if (report.mood.average != null) {
      averages.add('настроение ${_fmt(report.mood.average)} из 5');
    }
    if (report.energy.average != null) {
      averages.add('энергия ${_fmt(report.energy.average)} из 5');
    }
    if (report.sleep.average != null) {
      averages.add('сон ${_fmt(report.sleep.average)} ч');
    }
    if (report.hp.average != null) {
      averages.add('HP ${report.hp.average!.round()}');
    }
    if (averages.isNotEmpty) {
      parts.add('Средние значения: ${averages.join(', ')}.');
    }
    final deltas = <String>[];
    if (report.mood.delta != null) {
      deltas.add('настроение ${_signed(report.mood.delta!)}');
    }
    if (report.energy.delta != null) {
      deltas.add('энергия ${_signed(report.energy.delta!)}');
    }
    if (report.sleep.delta != null) {
      deltas.add('сон ${_signed(report.sleep.delta!)} ч');
    }
    if (report.hp.delta != null) {
      deltas.add('HP ${_signedInt(report.hp.delta!)}');
    }
    if (deltas.isNotEmpty) {
      parts.add('По сравнению с прошлой неделей: ${deltas.join(', ')}.');
    }
    if (input.activities.isNotEmpty) {
      final activity = input.activities.first;
      parts.add(
        'Чаще возвращает HP активность «${activity.activity.name}»: '
        '+${activity.weeklyGain} HP в неделю при частоте '
        '${activity.param.round()}/7'
        '${activity.mentions > 0 ? ', упоминаний в дневнике: ${activity.mentions}' : ''}.',
      );
    }

    final highlights = <String>[
      for (final insight in report.insights) '${insight.title}: ${insight.text}',
    ];
    if (input.hpChange != null) {
      highlights.add(
        input.hpChange! >= 0
            ? 'HP за неделю вырос на ${input.hpChange} ед.'
            : 'HP за неделю снизился на ${input.hpChange!.abs()} ед. — '
                'стоит уделить внимание отдыху и сну.',
      );
    }
    if (input.activities.isNotEmpty) {
      final best = input.activities.first;
      highlights.add(
        'Активность «${best.activity.name}» даёт до +${best.weeklyGain} HP '
        'в неделю.',
      );
    }
    if (highlights.isEmpty) {
      highlights.add('Продолжайте вести дневник — наблюдения появятся позже.');
    }

    return WeeklySummaryResult(
      title: 'Итоги недели',
      text: parts.join(' '),
      highlights: highlights.take(5).toList(),
      plan: plan,
      usedAi: false,
      aiStatus: aiStatus,
      generatedAt: input.generatedAt,
    );
  }

  static String _fmt(double? value) {
    if (value == null) return '—';
    return value.toStringAsFixed(1).replaceAll('.', ',');
  }

  static String _signed(double value) {
    final text = value.abs().toStringAsFixed(1).replaceAll('.', ',');
    if (value > 0.05) return '+$text';
    if (value < -0.05) return '−$text';
    return '0,0';
  }

  static String _signedInt(double value) {
    final rounded = value.round();
    if (rounded > 0) return '+$rounded';
    if (rounded < 0) return '−${rounded.abs()}';
    return '0';
  }
}
