import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:project_hp/features/catalog/data/catalog_repository.dart';
import 'package:project_hp/features/catalog/data/selection_repository.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma_details.dart';
import 'package:project_hp/features/diary/data/diary_repository.dart';
import 'package:project_hp/features/hp/data/hp_repository.dart';
import 'package:project_hp/features/profile/data/profile_repository.dart';
import 'package:project_hp/features/reports/domain/entities/health_report_data.dart';
import 'package:project_hp/features/trends/domain/services/trend_analytics.dart';

class ReportService {
  ReportService({
    required ProfileRepository profileRepository,
    required SelectionRepository selectionRepository,
    required CatalogRepository catalogRepository,
    required DiaryRepository diaryRepository,
    required HpRepository hpRepository,
  })  : _profileRepository = profileRepository,
        _selectionRepository = selectionRepository,
        _catalogRepository = catalogRepository,
        _diaryRepository = diaryRepository,
        _hpRepository = hpRepository;

  final ProfileRepository _profileRepository;
  final SelectionRepository _selectionRepository;
  final CatalogRepository _catalogRepository;
  final DiaryRepository _diaryRepository;
  final HpRepository _hpRepository;

  static const String disclaimer =
      'Отчёт сформирован приложением My HP на устройстве пользователя. '
      'Он не является медицинским заключением или диагнозом; '
      'HP — игровая метрика.';

  Future<HealthReportData> collect({
    required DateTime from,
    required DateTime to,
  }) async {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day, 23, 59, 59, 999);
    final endExclusive = DateTime(to.year, to.month, to.day + 1);
    final user = await _profileRepository.getUser();
    final gender = user?.gender ?? 'male';

    final diseaseIds = await _selectionRepository.getDiseases();
    final diseaseParams = await _selectionRepository.getDiseaseParams();
    final diseases = await _catalogRepository.getDiseasesByIds(
      diseaseIds,
      gender: gender,
    );

    final traumaIds = await _selectionRepository.getTraumas();
    final traumaDetails = await _selectionRepository.getTraumaDetails();
    final traumas = await _catalogRepository.getTraumasByIds(traumaIds);

    final activityIds = await _selectionRepository.getActivities();
    final activityParams = await _selectionRepository.getActivityParams();
    final activities = await _catalogRepository.getActivitiesByIds(
      activityIds,
    );

    final allDiary = await _diaryRepository.load();
    final diary = allDiary
        .where((e) => !e.date.isBefore(start) && e.date.isBefore(endExclusive))
        .toList();
    final allHp = await _hpRepository.getHistory();
    final hp = allHp
        .where((r) => !r.time.isBefore(start) && r.time.isBefore(endExclusive))
        .toList();

    final days = DateTime.utc(to.year, to.month, to.day)
            .difference(DateTime.utc(from.year, from.month, from.day))
            .inDays +
        1;
    final trends = TrendAnalytics.build(
      diary: allDiary,
      hpHistory: allHp,
      days: days,
      now: end,
    );

    return HealthReportData(
      from: start,
      to: end,
      generatedAt: DateTime.now(),
      user: user,
      diseases: [
        for (final disease in diseases)
          ReportDisease(
            disease: disease,
            param: diseaseParams[disease.id] ?? 1.0,
          ),
      ],
      traumas: [
        for (final trauma in traumas)
          ReportTrauma(
            trauma: trauma,
            details: traumaDetails[trauma.id] ??
                const TraumaDetails(param: 1.0),
          ),
      ],
      activities: [
        for (final activity in activities)
          ReportActivity(
            activity: activity,
            param: activityParams[activity.id] ?? 1.0,
          ),
      ],
      diary: diary,
      hpHistory: hp,
      trends: trends,
    );
  }

  Future<Uint8List> buildPdf({
    required DateTime from,
    required DateTime to,
  }) async {
    final data = await collect(from: from, to: to);
    return buildPdfFromData(data);
  }

  Future<String> buildCsv({
    required DateTime from,
    required DateTime to,
  }) async {
    final data = await collect(from: from, to: to);
    return buildCsvFromData(data);
  }

  Future<Uint8List> buildPdfFromData(HealthReportData data) async {
    final regularData = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
    final regular = pw.Font.ttf(regularData);
    final bold = pw.Font.ttf(boldData);

    final base = pw.TextStyle(font: regular, fontSize: 10, lineSpacing: 2);
    final boldSmall = pw.TextStyle(font: bold, fontSize: 10);
    final h1 = pw.TextStyle(
      font: bold,
      fontSize: 20,
      color: PdfColor.fromInt(0xFF2D2F45),
    );
    final h2 = pw.TextStyle(
      font: bold,
      fontSize: 13,
      color: PdfColor.fromInt(0xFF5B67CA),
    );
    final muted = pw.TextStyle(
      font: regular,
      fontSize: 8.5,
      color: PdfColors.grey700,
    );

    pw.Widget section(String title) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
          child: pw.Text(title, style: h2),
        );
    pw.Widget line(String text, {pw.TextStyle? style}) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Text(text, style: style ?? base),
        );
    pw.Widget infoRow(String label, String value) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(
                width: 130,
                child: pw.Text(label, style: boldSmall),
              ),
              pw.Expanded(child: pw.Text(value, style: base)),
            ],
          ),
        );

    final doc = pw.Document(
      title: 'My HP — отчёт для врача',
      author: 'My HP',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Text('My HP — отчёт для врача', style: h1),
          pw.SizedBox(height: 4),
          pw.Text(
            'Период: ${_date(data.from)} — ${_date(data.to)} · '
            'Сформировано: ${_dateTime(data.generatedAt)}',
            style: muted,
          ),
          pw.SizedBox(height: 8),
          pw.Text(disclaimer, style: muted),
          section('Пациент'),
          if (data.user == null)
            line('Профиль не заполнен')
          else ...[
            infoRow('Имя', data.user!.name),
            infoRow(
              'Возраст / пол',
              '${data.user!.age} лет · ${data.user!.genderLabel}',
            ),
            infoRow(
              'Рост / вес',
              '${data.user!.height.toStringAsFixed(0)} см · '
                  '${data.user!.weight.toStringAsFixed(1)} кг',
            ),
            infoRow('ИМТ', data.user!.bmi.toStringAsFixed(1)),
          ],
          section('Выбранные болезни'),
          if (data.diseases.isEmpty)
            line('Не выбрано')
          else
            for (final item in data.diseases)
              line(
                '• ${item.disease.name} (${item.disease.id}) · '
                'параметр ${_fmtNumber(item.param)}',
              ),
          section('Симптомы и травмы'),
          if (data.traumas.isEmpty)
            line('Не выбрано')
          else
            for (final item in data.traumas) ...[
              line(
                '• ${item.trauma.name} · '
                'интенсивность ${_fmtNumber(item.details.param)}',
              ),
              if (item.details.trackingLabel != null)
                line('   ${item.details.trackingLabel}', style: muted),
            ],
          section('Активности'),
          if (data.activities.isEmpty)
            line('Не выбрано')
          else
            for (final item in data.activities)
              line(
                '• ${item.activity.name} · '
                'частота ${_fmtNumber(item.param)}/7',
              ),
          section('Тренды за период'),
          infoRow(
            'Средние',
            'настроение ${_fmtNullable(data.trends.mood.average)} · '
                'энергия ${_fmtNullable(data.trends.energy.average)} · '
                'сон ${_fmtNullable(data.trends.sleep.average)} ч · '
                'HP ${_fmtNullable(data.trends.hp.average)}',
          ),
          if (data.trends.insights.isEmpty)
            line('Недостаточно данных для наблюдений', style: muted)
          else
            for (final insight in data.trends.insights)
              line('• ${insight.title}: ${insight.text}'),
          section('Дневник'),
          if (data.diary.isEmpty)
            line('Нет записей за период')
          else
            for (final entry in data.diary) ...[
              line(
                '${_date(entry.date)} · настроение ${entry.mood}/5 · '
                'энергия ${entry.energy}/5 · '
                'сон ${entry.sleepHours.toStringAsFixed(1)} ч',
                style: boldSmall,
              ),
              if (entry.note.trim().isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 10, bottom: 6),
                  child: pw.Text(entry.note.trim(), style: base),
                ),
            ],
          section('История HP'),
          if (data.hpHistory.isEmpty)
            line('Нет замеров за период')
          else
            for (final record in data.hpHistory)
              line('${_dateTime(record.time)} — ${record.hp} HP'),
        ],
      ),
    );

    return doc.save();
  }

  String buildCsvFromData(HealthReportData data) {
    final buffer = StringBuffer('\uFEFF');
    // CSV использует точку с запятой и BOM для корректного открытия в Excel.
    void row(List<Object?> cells) {
      buffer.write(cells.map(_csvCell).join(';'));
      buffer.write('\r\n');
    }

    row(['My HP — отчёт для врача']);
    row(['Период', '${_date(data.from)} — ${_date(data.to)}']);
    row(['Сформировано', _dateTime(data.generatedAt)]);
    row([disclaimer]);
    row([]);
    row(['ПРОФИЛЬ']);
    if (data.user == null) {
      row(['Профиль не заполнен']);
    } else {
      row(['Имя', data.user!.name]);
      row(['Возраст', data.user!.age]);
      row(['Пол', data.user!.genderLabel]);
      row(['Рост, см', data.user!.height.toStringAsFixed(0)]);
      row(['Вес, кг', data.user!.weight.toStringAsFixed(1)]);
      row(['ИМТ', data.user!.bmi.toStringAsFixed(1)]);
    }
    row([]);
    row(['БОЛЕЗНИ']);
    row(['Код', 'Название', 'Параметр']);
    if (data.diseases.isEmpty) row(['Не выбрано']);
    for (final item in data.diseases) {
      row([
        item.disease.id,
        item.disease.name,
        _fmtNumber(item.param),
      ]);
    }
    row([]);
    row(['СИМПТОМЫ И ТРАВМЫ']);
    row(['Название', 'Интенсивность', 'Начало', 'Длительность, дней']);
    if (data.traumas.isEmpty) row(['Не выбрано']);
    for (final item in data.traumas) {
      row([
        item.trauma.name,
        _fmtNumber(item.details.param),
        item.details.startedAtLabel ?? '',
        item.details.durationDays ?? '',
      ]);
    }
    row([]);
    row(['АКТИВНОСТИ']);
    row(['Название', 'Частота в неделю']);
    if (data.activities.isEmpty) row(['Не выбрано']);
    for (final item in data.activities) {
      row([item.activity.name, _fmtNumber(item.param)]);
    }
    row([]);
    row(['ТРЕНДЫ ЗА ПЕРИОД (дней: ${data.trends.days})']);
    row(['Настроение', 'Энергия', 'Сон, ч', 'HP']);
    row([
      _fmtNullable(data.trends.mood.average),
      _fmtNullable(data.trends.energy.average),
      _fmtNullable(data.trends.sleep.average),
      _fmtNullable(data.trends.hp.average),
    ]);
    row([]);
    row(['НАБЛЮДЕНИЯ']);
    if (data.trends.insights.isEmpty) {
      row(['Недостаточно данных для наблюдений']);
    } else {
      for (final insight in data.trends.insights) {
        row([insight.title, insight.text]);
      }
    }
    row([]);
    row(['ДНЕВНИК']);
    row(['Дата', 'Настроение', 'Энергия', 'Сон, ч', 'Заметка']);
    if (data.diary.isEmpty) row(['Нет записей за период']);
    for (final entry in data.diary) {
      row([
        _date(entry.date),
        entry.mood,
        entry.energy,
        entry.sleepHours.toStringAsFixed(1),
        entry.note.trim(),
      ]);
    }
    row([]);
    row(['ИСТОРИЯ HP']);
    row(['Дата и время', 'HP']);
    if (data.hpHistory.isEmpty) row(['Нет замеров за период']);
    for (final record in data.hpHistory) {
      row([_dateTime(record.time), record.hp]);
    }
    return buffer.toString();
  }

  static String _csvCell(Object? value) {
    final text = value?.toString() ?? '';
    if (text.contains(';') ||
        text.contains('"') ||
        text.contains('\n') ||
        text.contains('\r')) {
      return '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  static String _date(DateTime value) =>
      '${_two(value.day)}.${_two(value.month)}.${value.year}';

  static String _dateTime(DateTime value) =>
      '${_date(value)} ${_two(value.hour)}:${_two(value.minute)}';

  static String _fmtNumber(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(1).replaceAll('.', ',');
  }

  static String _fmtNullable(double? value) =>
      value == null ? '—' : value.toStringAsFixed(1).replaceAll('.', ',');
}
