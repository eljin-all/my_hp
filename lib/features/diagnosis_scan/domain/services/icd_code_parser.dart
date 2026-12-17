/// Вхождение кода МКБ-10 в распознанном тексте.
class DiagnosisCodeHit {
  final String code;
  final String raw;
  final String line;
  final int lineIndex;
  final bool questionable;

  const DiagnosisCodeHit({
    required this.code,
    required this.raw,
    required this.line,
    required this.lineIndex,
    required this.questionable,
  });
}

/// Извлекает и нормализует коды МКБ-10 из текста заключения врача.
///
/// Учитывает типичные ошибки OCR: `G43.O` → `G43.0`, запятую вместо точки,
/// кириллические двойники латинских букв (`С43.0`, `G4З.0`) и суффикс пола
/// `_f` / `_m`.
class IcdCodeParser {
  static final RegExp _candidatePattern = RegExp(
    r'[A-Za-zА-Яа-яЁё][0-9OoОоЗзІіIl|][0-9OoОоЗзІіIl|]'
    r'(?:[.,]\s?[0-9OoОоЗзІіIl|]{1,2})?'
    r'(?:_[fmFM])?',
  );

  static final RegExp _negationPattern = RegExp(
    r'(под\s+вопросом|исключ[а-я]*|не\s+подтвержд[а-я]*|'
    r'не\s+выявлен[а-я]*|не\s+обнаруж[а-я]*|не\s+исключ[а-я]*|'
    r'дифференциальн[а-я]*|диф\.?\s*диагноз|\bснят[а-я]*)',
  );

  static const Map<String, String> _latinFirstLetter = {
    'А': 'A',
    'В': 'B',
    'С': 'C',
    'Е': 'E',
    'Н': 'H',
    'К': 'K',
    'М': 'M',
    'О': 'O',
    'Р': 'P',
    'Т': 'T',
    'У': 'Y',
    'Х': 'X',
    'І': 'I',
    'Ј': 'J',
    'З': 'Z',
  };

  static const Map<String, String> _digitLookalikes = {
    'O': '0',
    'О': '0',
    'З': '3',
    'І': '1',
    'I': '1',
    'L': '1',
    '|': '1',
  };

  /// Возвращает нормализованный код вида `G43.0` или `null`, если токен
  /// не похож на код МКБ-10.
  static String? normalizeCode(String raw) {
    var token = raw.trim().replaceAll(RegExp(r'\s+'), '');
    if (token.length < 3) return null;

    token = token.toUpperCase();
    String? suffix;
    final suffixMatch = RegExp(r'_[FM]$').firstMatch(token);
    if (suffixMatch != null) {
      suffix = token.substring(suffixMatch.start).toLowerCase();
      token = token.substring(0, suffixMatch.start);
    }
    if (token.length < 3) return null;

    final first = _latinFirstLetter[token[0]] ?? token[0];
    if (!RegExp(r'^[A-Z]$').hasMatch(first)) return null;

    var rest = token.substring(1).replaceAll(',', '.');
    if (rest.contains(' ')) rest = rest.replaceAll(' ', '');
    final match = RegExp(
      r'^([0-9OОЗІIL|]{2})(?:\.([0-9OОЗІIL|]{1,2}))?$',
    ).firstMatch(rest);
    if (match == null) return null;

    String mapDigits(String value) {
      final buffer = StringBuffer();
      for (final char in value.split('')) {
        buffer.write(_digitLookalikes[char] ?? char);
      }
      return buffer.toString();
    }

    final main = mapDigits(match.group(1)!);
    final fractionRaw = match.group(2);
    final fraction = fractionRaw == null ? null : mapDigits(fractionRaw);
    return '$first$main${fraction == null ? '' : '.$fraction'}${suffix ?? ''}';
  }

  /// Классы A–Q и U — болезни; R (симптомы), S–T (травмы), V–Y (внешние
  /// причины) и Z (факторы) в дневник как болезни не добавляем.
  static bool isDiseaseClassCode(String code) {
    final normalized = code.trim().toUpperCase();
    if (normalized.isEmpty) return false;
    final first = _latinFirstLetter[normalized[0]] ?? normalized[0];
    return RegExp(r'^[A-QU]$').hasMatch(first);
  }

  /// Находит все коды МКБ-10 в тексте с контекстом строки.
  static List<DiagnosisCodeHit> extract(String text) {
    if (text.trim().isEmpty) return const [];
    final lines = text.split('\n');
    final hits = <DiagnosisCodeHit>[];
    for (final match in _candidatePattern.allMatches(text)) {
      final start = match.start;
      final end = match.end;
      if (_invalidBoundary(text, start, end)) continue;
      if (_isRangePart(text, start, end)) continue;
      final raw = match.group(0)!;
      final code = normalizeCode(raw);
      if (code == null) continue;
      final lineIndex = _lineIndexAt(text, start);
      final line = lineIndex < lines.length ? lines[lineIndex].trim() : raw;
      final previous = lineIndex > 0 && lineIndex - 1 < lines.length
          ? lines[lineIndex - 1].trim()
          : null;
      hits.add(
        DiagnosisCodeHit(
          code: code,
          raw: raw,
          line: line.isEmpty ? raw : line,
          lineIndex: lineIndex,
          questionable: isQuestionableContext(line, previousLine: previous),
        ),
      );
    }
    return hits;
  }

  /// Удаляет коды МКБ-10 из строки (например, чтобы искать название болезни
  /// отдельно от кода в скобках).
  static String removeCodes(String text) {
    if (text.isEmpty) return text;
    final buffer = StringBuffer();
    var last = 0;
    for (final match in _candidatePattern.allMatches(text)) {
      if (_invalidBoundary(text, match.start, match.end)) continue;
      if (normalizeCode(match.group(0)!) == null) continue;
      buffer.write(text.substring(last, match.start));
      buffer.write(' ');
      last = match.end;
    }
    buffer.write(text.substring(last));
    return buffer.toString();
  }

  /// Есть ли в строке (или в коротком заголовке над ней) признак
  /// «под вопросом» / «исключить» / «не подтверждён».
  static bool isQuestionableContext(String line, {String? previousLine}) {
    bool check(String value) {
      final lower = value
          .toLowerCase()
          .replaceAll('ё', 'е')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (lower.isEmpty) return false;
      if (_negationPattern.hasMatch(lower)) return true;
      return lower.endsWith('?');
    }

    if (check(line)) return true;
    if (previousLine != null) {
      final prev = previousLine.trim();
      if (prev.isNotEmpty && (prev.endsWith(':') || prev.length <= 24)) {
        if (check(prev)) return true;
      }
    }
    return false;
  }

  static bool _invalidBoundary(String text, int start, int end) {
    if (start > 0 && _isWordChar(text.codeUnitAt(start - 1))) return true;
    if (end < text.length && _isWordChar(text.codeUnitAt(end))) return true;
    return false;
  }

  static bool _isRangePart(String text, int start, int end) {
    if (start > 0 && text.codeUnitAt(start - 1) == 0x2D) return true;
    if (end < text.length && text.codeUnitAt(end) == 0x2D) {
      final tail = text.substring(end + 1);
      if (RegExp(r'^[A-Za-zА-Яа-яЁё]\d{2}').hasMatch(tail)) return true;
    }
    return false;
  }

  static bool _isWordChar(int codeUnit) {
    return (codeUnit >= 0x30 && codeUnit <= 0x39) ||
        (codeUnit >= 0x41 && codeUnit <= 0x5A) ||
        (codeUnit >= 0x61 && codeUnit <= 0x7A) ||
        codeUnit == 0x5F ||
        (codeUnit >= 0x0400 && codeUnit <= 0x04FF);
  }

  static int _lineIndexAt(String text, int offset) {
    var line = 0;
    for (var i = 0; i < offset && i < text.length; i++) {
      if (text.codeUnitAt(i) == 0x0A) line++;
    }
    return line;
  }
}
