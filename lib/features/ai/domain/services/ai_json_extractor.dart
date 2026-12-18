import 'dart:convert';

import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';

/// Общий разбор JSON-ответов AI и хелперы для строковых полей.
class AiJsonExtractor {
  const AiJsonExtractor._();

  static Map<String, dynamic> extractObject(String content) {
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
      throw const AiException(
        AiErrorType.badResponse,
        'AI вернул ответ не в JSON.',
      );
    }
    try {
      final decoded = jsonDecode(text.substring(start, end + 1));
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // Ниже отдадим понятную ошибку.
    }
    throw const AiException(
      AiErrorType.badResponse,
      'Не получилось разобрать ответ AI.',
    );
  }

  static String asString(dynamic value) =>
      value == null ? '' : value.toString();

  /// Схлопывает пробелы и обрезает строку с многоточием.
  static String collapseAndClip(String value, int maxLength) {
    final collapsed = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clip(collapsed, maxLength);
  }

  static String clip(String value, int maxLength) {
    if (value.length <= maxLength) return value;
    return '${value.substring(0, maxLength).trim()}…';
  }
}
