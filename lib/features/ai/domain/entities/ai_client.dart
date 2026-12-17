import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';

class AiRequestMessage {
  final String role;
  final String content;

  const AiRequestMessage({required this.role, required this.content});

  Map<String, dynamic> toJson() => {'role': role, 'content': content};
}

class AiChatRequest {
  final List<AiRequestMessage> messages;
  final double temperature;
  final int maxTokens;
  final bool jsonMode;

  const AiChatRequest({
    required this.messages,
    this.temperature = 0.2,
    this.maxTokens = 4000,
    this.jsonMode = true,
  });
}

/// Токен отмены, который передаётся в транспорт и проверяется между шагами.
class AiCancellationToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;

  void throwIfCancelled() {
    if (_cancelled) {
      throw const AiException.cancelled();
    }
  }
}

/// Контракт AI-транспорта: dev-клиент напрямую или prod-клиент через прокси.
abstract class AiClient {
  /// Техническое имя бэкенда: `direct`, `proxy` или тестовый.
  String get backendId;

  /// Модель для метаданных ответа.
  String get modelLabel;

  /// Настроен ли транспорт (ключ/URL прокси).
  Future<bool> isConfigured();

  /// Возвращает полный текст ответа. При поддержке стриминга вызывает
  /// [onDelta] с накопленным текстом по мере поступления чанков.
  Future<String> complete(
    AiChatRequest request, {
    AiCancellationToken? cancellation,
    void Function(String cumulativeText)? onDelta,
  });

  /// Немедленно прерывает активный HTTP-запрос (кнопка «Остановить»).
  Future<void> cancel();

  Future<void> dispose() async {}
}
