import 'package:http/http.dart' as http;

import 'package:project_hp/core/config/ai_config.dart';
import 'package:project_hp/features/ai/data/ai_http_transport.dart';
import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';

/// Клиент собственного AI-прокси для production-сборок.
/// В APK нет ключа провайдера: его добавляет сервер (см. `server/ai_proxy`).
class ProxyAiClient implements AiClient {
  ProxyAiClient({
    String? baseUrl,
    String? model,
    Future<String?> Function()? tokenLoader,
    http.Client Function()? clientFactory,
    Duration timeout = AiConfig.timeout,
    int maxRetries = AiConfig.maxRetries,
    Duration retryBaseDelay = const Duration(milliseconds: 400),
  })  : _baseUrl = _trimSlash(baseUrl ?? AiConfig.proxyBaseUrl),
        _model = model ?? AiConfig.model,
        _tokenLoader = tokenLoader,
        _transport = OpenAiTransport(
          clientFactory: clientFactory,
          timeout: timeout,
          maxRetries: maxRetries,
          retryBaseDelay: retryBaseDelay,
          directMode: false,
        );

  final String _baseUrl;
  final String _model;
  final Future<String?> Function()? _tokenLoader;
  final OpenAiTransport _transport;

  static String _trimSlash(String value) {
    return value.endsWith('/') ? value.substring(0, value.length - 1) : value;
  }

  @override
  String get backendId => 'proxy';

  @override
  String get modelLabel => _model;

  @override
  Future<bool> isConfigured() async => _baseUrl.isNotEmpty;

  @override
  Future<String> complete(
    AiChatRequest request, {
    AiCancellationToken? cancellation,
    void Function(String cumulativeText)? onDelta,
  }) async {
    if (_baseUrl.isEmpty) {
      throw const AiException(
        AiErrorType.notConfigured,
        'AI-прокси не настроен. Укажи AI_PROXY_URL при сборке.',
      );
    }
    final token = (await _tokenLoader?.call())?.trim();
    final uri = Uri.parse('$_baseUrl/v1/chat/completions');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'User-Agent': AiConfig.userAgent,
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    final body = <String, dynamic>{
      'model': _model,
      'messages': request.messages.map((m) => m.toJson()).toList(),
      'temperature': request.temperature,
      'max_tokens': request.maxTokens,
    };
    return _transport.complete(
      uri: uri,
      headers: headers,
      body: body,
      jsonMode: request.jsonMode,
      cancellation: cancellation,
      onDelta: onDelta,
    );
  }

  @override
  Future<void> cancel() => _transport.cancel();

  @override
  Future<void> dispose() => _transport.dispose();
}
