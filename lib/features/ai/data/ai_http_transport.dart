import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';

class _FormatRejected implements Exception {
  const _FormatRejected();
}

/// Общий HTTP-транспорт для OpenAI-совместимых эндпоинтов:
/// стриминг SSE, ретраи с backoff, отмена активного запроса и
/// нормализация ошибок в [AiException].
class OpenAiTransport {
  OpenAiTransport({
    http.Client Function()? clientFactory,
    this.timeout = const Duration(seconds: 30),
    this.maxRetries = 2,
    this.retryBaseDelay = const Duration(milliseconds: 400),
    this.directMode = true,
  }) : _clientFactory = clientFactory ?? http.Client.new;

  final http.Client Function() _clientFactory;
  final Duration timeout;
  final int maxRetries;
  final Duration retryBaseDelay;
  final bool directMode;

  http.Client? _activeClient;
  bool _cancelActive = false;

  Future<String> complete({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    required bool jsonMode,
    AiCancellationToken? cancellation,
    void Function(String cumulativeText)? onDelta,
  }) async {
    _cancelActive = false;
    AiException? lastError;

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      cancellation?.throwIfCancelled();
      if (_cancelActive) throw const AiException.cancelled();
      try {
        final content = await _completeAttempt(
          uri: uri,
          headers: headers,
          body: body,
          jsonMode: jsonMode,
          allowFormatRetry: true,
          cancellation: cancellation,
          onDelta: onDelta,
        );
        if (content.trim().isEmpty) {
          throw const AiException(
            AiErrorType.badResponse,
            'AI не вернул текст ответа.',
          );
        }
        return content;
      } on AiException catch (error) {
        if (error.type == AiErrorType.cancelled ||
            _cancelActive ||
            (cancellation?.isCancelled ?? false)) {
          throw const AiException.cancelled();
        }
        lastError = error;
        if (!error.isRetryable || attempt >= maxRetries) {
          rethrow;
        }
        await _backoff(attempt, cancellation);
      }
    }
    throw lastError ??
        const AiException(
          AiErrorType.unknown,
          'Не удалось получить ответ AI.',
        );
  }

  Future<String> _completeAttempt({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    required bool jsonMode,
    required bool allowFormatRetry,
    AiCancellationToken? cancellation,
    void Function(String cumulativeText)? onDelta,
  }) async {
    final requestBody = Map<String, dynamic>.from(body);
    if (jsonMode) {
      requestBody['response_format'] = {'type': 'json_object'};
    }

    try {
      final streamed = await _sendRequest(
        uri: uri,
        headers: headers,
        body: {...requestBody, 'stream': true},
        cancellation: cancellation,
        onDelta: onDelta,
      );
      if (streamed.trim().isNotEmpty) return streamed;
      // Некоторые совместимые API отдают пустой SSE — пробуем обычный ответ.
      final nonStream = await _sendRequest(
        uri: uri,
        headers: headers,
        body: {...requestBody, 'stream': false},
        cancellation: cancellation,
        onDelta: onDelta,
      );
      return nonStream;
    } on _FormatRejected {
      if (!allowFormatRetry || !jsonMode) {
        throw const AiException(
          AiErrorType.badRequest,
          'AI не принял запрос (400). Можно попробовать ещё раз.',
        );
      }
      return _completeAttempt(
        uri: uri,
        headers: headers,
        body: body,
        jsonMode: false,
        allowFormatRetry: false,
        cancellation: cancellation,
        onDelta: onDelta,
      );
    }
  }

  Future<String> _sendRequest({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    AiCancellationToken? cancellation,
    void Function(String cumulativeText)? onDelta,
  }) async {
    cancellation?.throwIfCancelled();
    if (_cancelActive) throw const AiException.cancelled();

    final client = _clientFactory();
    _activeClient = client;
    try {
      cancellation?.throwIfCancelled();
      if (_cancelActive) throw const AiException.cancelled();
      final request = http.Request('POST', uri)
        ..headers.addAll(headers)
        ..body = jsonEncode(body);
      final streamed = await client.send(request).timeout(timeout);

      if (streamed.statusCode != 200) {
        String errorBody = '';
        try {
          errorBody =
              await streamed.stream.bytesToString().timeout(timeout);
        } catch (_) {
          errorBody = '';
        }
        if (streamed.statusCode == 400 &&
            body.containsKey('response_format')) {
          throw const _FormatRejected();
        }
        throw _mapHttpError(streamed.statusCode, errorBody);
      }

      final contentType =
          (streamed.headers['content-type'] ?? '').toLowerCase();
      if (contentType.contains('text/event-stream')) {
        return await _readSse(
          streamed.stream,
          cancellation: cancellation,
          onDelta: onDelta,
        );
      }

      final responseBody =
          await streamed.stream.bytesToString().timeout(timeout);
      cancellation?.throwIfCancelled();
      final content = _extractContent(responseBody);
      onDelta?.call(content);
      return content;
    } on _FormatRejected {
      rethrow;
    } on AiException {
      rethrow;
    } on TimeoutException {
      if (_cancelActive || (cancellation?.isCancelled ?? false)) {
        throw const AiException.cancelled();
      }
      throw const AiException(
        AiErrorType.timeout,
        'AI не ответил за 30 секунд. Проверь интернет и попробуй снова.',
      );
    } catch (error) {
      if (_cancelActive || (cancellation?.isCancelled ?? false)) {
        throw const AiException.cancelled();
      }
      throw AiException(
        AiErrorType.network,
        'Не удалось связаться с AI: $error',
      );
    } finally {
      if (identical(_activeClient, client)) _activeClient = null;
      client.close();
    }
  }

  Future<String> _readSse(
    http.ByteStream stream, {
    AiCancellationToken? cancellation,
    void Function(String cumulativeText)? onDelta,
  }) async {
    final buffer = StringBuffer();
    final lines = stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .timeout(timeout);

    await for (final line in lines) {
      cancellation?.throwIfCancelled();
      if (_cancelActive) throw const AiException.cancelled();
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith(':')) continue;
      if (!trimmed.startsWith('data:')) continue;
      final data = trimmed.substring(5).trim();
      if (data == '[DONE]') break;

      try {
        final decoded = jsonDecode(data);
        if (decoded is! Map) continue;
        final error = decoded['error'];
        if (error != null) {
          final message = error is Map
              ? (error['message'] ?? error.toString()).toString()
              : error.toString();
          throw AiException(
            AiErrorType.badResponse,
            'AI вернул ошибку: $message',
          );
        }
        final choices = decoded['choices'];
        if (choices is! List || choices.isEmpty) continue;
        final first = choices.first;
        if (first is! Map) continue;
        final delta = first['delta'];
        if (delta is! Map) continue;
        final content = delta['content'];
        String? piece;
        if (content is String) {
          piece = content;
        } else if (content is List) {
          piece = content
              .map((part) => part is Map ? (part['text'] ?? '').toString() : '')
              .join();
        }
        if (piece != null && piece.isNotEmpty) {
          buffer.write(piece);
          onDelta?.call(buffer.toString());
        }
      } on AiException {
        rethrow;
      } catch (_) {
        // Игнорируем повреждённый чанк, продолжим читать поток.
      }
    }
    return buffer.toString();
  }

  String _extractContent(String responseBody) {
    dynamic decoded;
    try {
      decoded = jsonDecode(responseBody);
    } catch (_) {
      throw const AiException(
        AiErrorType.badResponse,
        'Неожиданный формат ответа AI.',
      );
    }
    if (decoded is! Map) {
      throw const AiException(
        AiErrorType.badResponse,
        'Неожиданный формат ответа AI.',
      );
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiException(
        AiErrorType.badResponse,
        'AI вернул пустой ответ.',
      );
    }
    final first = choices.first;
    final message = first is Map ? first['message'] : null;
    if (message is! Map) {
      throw const AiException(
        AiErrorType.badResponse,
        'AI вернул пустой ответ.',
      );
    }
    final content = message['content'];
    if (content is String && content.trim().isNotEmpty) return content;
    throw const AiException(
      AiErrorType.badResponse,
      'AI не вернул текст ответа.',
    );
  }

  AiException _mapHttpError(int statusCode, String body) {
    if (statusCode == 401) {
      return AiException(
        AiErrorType.unauthorized,
        directMode
            ? 'OpenCode Go не принял ключ. Проверь ключ в ai_secrets.dart.'
            : 'AI-прокси не принял токен. Проверь настройки прокси.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 403) {
      return AiException(
        AiErrorType.forbidden,
        directMode
            ? 'Ключ не покрыт подпиской OpenCode Go или закончился лимит.'
            : 'Прокси запретил запрос. Проверь токен или лимиты.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 429) {
      return AiException(
        AiErrorType.rateLimited,
        'Лимит запросов исчерпан. Попробуй позже или смени модель.',
        statusCode: statusCode,
      );
    }
    if (statusCode >= 500) {
      return AiException(
        AiErrorType.server,
        'AI ответил ошибкой $statusCode. Можно попробовать ещё раз.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 400) {
      return AiException(
        AiErrorType.badRequest,
        'AI не принял запрос (400). Можно попробовать ещё раз.',
        statusCode: statusCode,
      );
    }
    return AiException(
      AiErrorType.unknown,
      'AI ответил ошибкой $statusCode. Можно попробовать ещё раз.',
      statusCode: statusCode,
    );
  }

  Future<void> _backoff(int attempt, AiCancellationToken? cancellation) async {
    var delay = retryBaseDelay * (1 << attempt);
    if (delay > const Duration(seconds: 3)) {
      delay = const Duration(seconds: 3);
    }
    final step = delay < const Duration(milliseconds: 100)
        ? delay
        : const Duration(milliseconds: 100);
    if (step <= Duration.zero) return;
    var elapsed = Duration.zero;
    while (elapsed < delay) {
      cancellation?.throwIfCancelled();
      if (_cancelActive) throw const AiException.cancelled();
      await Future<void>.delayed(step);
      elapsed += step;
    }
  }

  Future<void> cancel() async {
    _cancelActive = true;
    final client = _activeClient;
    _activeClient = null;
    try {
      client?.close();
    } catch (_) {}
  }

  Future<void> dispose() => cancel();
}
