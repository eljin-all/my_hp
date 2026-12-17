import 'package:project_hp/features/diagnosis_scan/domain/services/icd_code_parser.dart';

class DiagnosisTextSegment {
  final String text;
  final String sourceLine;
  final List<int> lineIndexes;
  final bool questionable;

  const DiagnosisTextSegment({
    required this.text,
    required this.sourceLine,
    required this.lineIndexes,
    required this.questionable,
  });

  int get lineIndex => lineIndexes.isEmpty ? 0 : lineIndexes.first;
}

/// Готовит распознанный текст к разбору: выделяет фрагменты с диагнозами
/// и вырезает персональные данные перед возможной отправкой в AI.
class DiagnosisTextProcessor {
  static const int defaultMaxExcerptChars = 4000;

  static final RegExp _cuePattern = RegExp(
    r'(?:^|[^а-яa-z])(диагноз[а-я]*|заключени[ея]|'
    r'мкб(?:\s*[-–]?\s*10)?|сопутств[а-я]*)(?=$|[^а-яa-z])',
  );

  static final RegExp _stopPattern = RegExp(
    r'^(жалобы|анамнез|объективн[а-я]*|обследован[а-я]*|'
    r'рекомендац[а-я]*|лечение|назначен[а-я]*|анализы|узи|мрт|кт|'
    r'осмотр|статус|дата|врач|подпись|печать|пациент[а-я]*|фио|'
    r'адрес|телефон)',
  );

  static final RegExp _personalLinePattern = RegExp(
    r'^(фио|пациент[а-я]*|дата\s+рождения|д\.?\s*р\.|адрес|'
    r'телефон|полис[а-я]*|снилс|паспорт[а-я]*|врач|'
    r'место\s+(?:жительства|работы|уч[её]бы))(?=$|[\s:.\-–—])',
  );

  static final RegExp _fullNamePattern = RegExp(
    r'^[А-ЯЁ][а-яё-]+\s+[А-ЯЁ][а-яё-]+\s+[А-ЯЁ][а-яё-]+(?:\s|,|$)',
  );

  static final RegExp _initialsNamePattern = RegExp(
    r'^[А-ЯЁ][а-яё-]+\s+[А-ЯЁ]\.\s?[А-ЯЁ]\.(?:\s|,|$)',
  );

  static final RegExp _segmentLabelPattern = RegExp(
    r'^\s*(?:[-–—•*]|\d+[\).])?\s*'
    r'(основн[а-я]*|сопутств[а-я]*|заключительн[а-я]*|'
    r'клиническ[а-я]*|предварительн[а-я]*|диагноз[а-я]*|'
    r'заключени[ея]|код\s+по\s+мкб(?:\s*[-–]?\s*10)?|'
    r'мкб(?:\s*[-–]?\s*10)?)\s*[:\-–—]?\s*',
    caseSensitive: false,
  );

  static String _lower(String value) {
    return value.toLowerCase().replaceAll('ё', 'е');
  }

  /// Выделяет фрагменты, которые могут быть названием диагноза.
  /// Строки одного блока диагноза склеиваются, чтобы перенос названия на
  /// следующую строку не превращался в отдельную ложную болезнь.
  static List<DiagnosisTextSegment> extractSegments(String text) {
    if (text.trim().isEmpty) return const [];
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final segments = <DiagnosisTextSegment>[];
    final nameParts = <String>[];
    final sourceLines = <String>[];
    final lineIndexes = <int>[];
    var blockOpen = false;
    var blockLines = 0;
    var blockQuestionable = false;

    void flush() {
      if (blockOpen && nameParts.isNotEmpty) {
        final rawName =
            nameParts.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
        final evidence =
            sourceLines.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
        final hasCodes = IcdCodeParser.extract(rawName).isNotEmpty;
        final parts = hasCodes ? [rawName] : rawName.split(';');
        for (final part in parts) {
          final cleaned = cleanSegment(part);
          if (cleaned == null) continue;
          segments.add(
            DiagnosisTextSegment(
              text: cleaned,
              sourceLine: evidence.isEmpty ? part.trim() : evidence,
              lineIndexes: List.unmodifiable(lineIndexes),
              questionable: blockQuestionable,
            ),
          );
        }
      }
      nameParts.clear();
      sourceLines.clear();
      lineIndexes.clear();
      blockOpen = false;
      blockLines = 0;
      blockQuestionable = false;
    }

    for (var i = 0; i < lines.length; i++) {
      final rawLine = lines[i].trim();
      if (rawLine.isEmpty) {
        if (blockOpen && nameParts.isNotEmpty) flush();
        continue;
      }
      final lower = _lower(rawLine);
      final questionable = IcdCodeParser.isQuestionableContext(
        rawLine,
        previousLine: i > 0 ? lines[i - 1] : null,
      );
      if (_cuePattern.hasMatch(lower)) {
        flush();
        blockOpen = true;
        blockLines = 0;
        blockQuestionable = questionable;
        sourceLines.add(rawLine);
        lineIndexes.add(i);
        final tail = _tailAfterCue(rawLine);
        if (tail.isNotEmpty) nameParts.add(tail);
        continue;
      }
      if (blockOpen) {
        if (_stopPattern.hasMatch(lower) || blockLines >= 3) {
          flush();
          continue;
        }
        nameParts.add(rawLine);
        sourceLines.add(rawLine);
        lineIndexes.add(i);
        if (questionable) blockQuestionable = true;
        blockLines++;
      }
    }
    flush();

    // Короткая заметка без заголовка («Мигрень») — пробуем целиком.
    if (segments.isEmpty) {
      final compact = text.trim();
      if (compact.length <= 160) {
        final cleaned = cleanSegment(compact);
        if (cleaned != null) {
          segments.add(
            DiagnosisTextSegment(
              text: cleaned,
              sourceLine: compact,
              lineIndexes: const [0],
              questionable: IcdCodeParser.isQuestionableContext(compact),
            ),
          );
        }
      }
    }
    return segments;
  }

  /// Собирает компактный и очищенный от персональных данных фрагмент
  /// документа для AI: строки с диагнозами, кодами МКБ-10 и продолжения.
  static String buildExcerpt(
    String text, {
    int maxChars = defaultMaxExcerptChars,
  }) {
    if (text.trim().isEmpty) return '';
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final selected = <int>{};
    var blockOpen = false;
    var blockLines = 0;

    for (var i = 0; i < lines.length; i++) {
      final rawLine = lines[i].trim();
      if (rawLine.isEmpty) {
        if (blockLines > 0) {
          blockOpen = false;
          blockLines = 0;
        }
        continue;
      }
      final lower = _lower(rawLine);
      if (_cuePattern.hasMatch(lower)) {
        selected.add(i);
        blockOpen = true;
        blockLines = 0;
        continue;
      }
      if (blockOpen) {
        if (_stopPattern.hasMatch(lower) || blockLines >= 3) {
          blockOpen = false;
          blockLines = 0;
        } else {
          selected.add(i);
          blockLines++;
        }
      }
      if (IcdCodeParser.extract(rawLine).isNotEmpty) {
        selected.add(i);
      }
    }

    final indices = selected.toList()..sort();
    final candidates = indices.isEmpty
        ? [
            for (var i = 0; i < lines.length; i++)
              if (lines[i].trim().isNotEmpty) i,
          ]
        : indices;

    final buffer = <String>[];
    var length = 0;
    for (final index in candidates) {
      final redacted = redactLine(lines[index]);
      if (redacted.isEmpty) continue;
      if (length + redacted.length + 1 > maxChars) {
        final remaining = maxChars - length - 1;
        if (remaining > 20) {
          buffer.add(redacted.substring(0, remaining).trim());
        }
        break;
      }
      buffer.add(redacted);
      length += redacted.length + 1;
    }
    return buffer.join('\n').trim();
  }

  /// Убирает строку с персональными данными или маскирует телефоны,
  /// длинные номера и e-mail.
  static String redactLine(String line) {
    var text = line.trim();
    if (text.isEmpty) return '';
    final lower = _lower(text);
    if (_personalLinePattern.hasMatch(lower)) return '';
    if (!_cuePattern.hasMatch(lower) &&
        IcdCodeParser.extract(text).isEmpty &&
        (_fullNamePattern.hasMatch(text) || _initialsNamePattern.hasMatch(text))) {
      return '';
    }
    text = text.replaceAll(
      RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+'),
      '[email]',
    );
    text = text.replaceAllMapped(
      RegExp(
        r'(^|[^\d])(?:\+7|8)?[\s\-()]*\d{3}[\s\-()]*\d{3}'
        r'[\s\-]*\d{2}[\s\-]*\d{2}(?!\d)',
      ),
      (match) => '${match.group(1)}[телефон]',
    );
    text = text.replaceAll(RegExp(r'\d{6,}'), '[номер]');
    return text.trim();
  }

  /// Убирает код МКБ-10, метки вроде «Основной диагноз:» и пунктуацию,
  /// оставляя название болезни для поиска по каталогу.
  static String? cleanSegment(String raw) {
    var text = IcdCodeParser.removeCodes(raw);
    text = text.replaceAll(RegExp(r'[()[\]{}]'), ' ');
    var changed = true;
    while (changed) {
      changed = false;
      final match = _segmentLabelPattern.firstMatch(text);
      if (match != null && match.end > 0) {
        text = text.substring(match.end);
        changed = true;
      }
    }
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    text = text
        .replaceFirst(RegExp(r'^[\s:;.,\-–—]+'), '')
        .replaceFirst(RegExp(r'[\s:;.,\-–—]+$'), '')
        .trim();
    if (text.length < 3 || text.length > 220) return null;
    if (!RegExp(r'[а-яёa-z]{3}', caseSensitive: false).hasMatch(text)) {
      return null;
    }
    return text;
  }

  static String _tailAfterCue(String line) {
    final lower = _lower(line);
    final match = _cuePattern.firstMatch(lower);
    if (match == null) return line.trim();
    var tail = line.substring(match.end).trim();
    final colon = tail.indexOf(':');
    if (colon >= 0 && colon <= 24) {
      tail = tail.substring(colon + 1);
    }
    // В строке мог остаться код или название после метки без двоеточия.
    tail = tail.trim();
    return tail.replaceFirst(RegExp(r'^[\s:;.,\-–—]+'), '').trim();
  }
}
