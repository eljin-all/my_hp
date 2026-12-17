import 'package:http/http.dart' as http;

import 'package:project_hp/core/config/ai_config.dart';
import 'package:project_hp/features/ai/data/ai_http_transport.dart';
import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';

/// Прямой клиент OpenCode Go (dev / локальная сборка).
class DirectOpenCodeClient implements AiClient {
  DirectOpenCodeClient({
    String? baseUrl,
    String? model,
    String? apiKey,
    Future<String?> Function()? apiKeyLoader,
    http.Client Function()? clientFactory,
    Duration timeout = AiConfig.timeout,
    int maxRetries = AiConfig.maxRetries,
    Duration retryBaseDelay = const Duration(milliseconds: 400),
  })  : _baseUrl = _trimSlash(baseUrl ?? AiConfig.directBaseUrl),
        _model = model ?? AiConfig.model,
        _explicitApiKey = apiKey,
        _apiKeyLoader = apiKeyLoader,
        _transport = OpenAiTransport(
          clientFactory: clientFactory,
          timeout: timeout,
          maxRetries: maxRetries,
          retryBaseDelay: retryBaseDelay,
          directMode: true,
        );

  final String _baseUrl;
  final String _model;
  final String? _explicitApiKey;
  final Future<String?> Function()? _apiKeyLoader;
  final OpenAiTransport _transport;

  static String _trimSlash(String value) {
    return value.endsWith('/') ? value.substring(0, value.length - 1) : value;
  }

  @override
  String get backendId => 'direct';

  @override
  String get modelLabel => _model;

  Future<String> _resolveKey() async {
    final explicit = _explicitApiKey?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final stored = (await _apiKeyLoader?.call())?.trim();
    if (stored != null && stored.isNotEmpty) return stored;
    final compiled = AiConfig.directApiKey.trim();
    if (compiled.isNotEmpty) return compiled;
    return '';
  }

  bool _isValidKey(String key) {
    return key.isNotEmpty && !key.startsWith('PASTE') && key != 'YOUR_KEY';
  }

  @override
  Future<bool> isConfigured() async => _isValidKey(await _resolveKey());

  @override
  Future<String> complete(
    AiChatRequest request, {
    AiCancellationToken? cancellation,
    void Function(String cumulativeText)? onDelta,
  }) async {
    final key = await _resolveKey();
    if (!_isValidKey(key)) {
      throw const AiException(
        AiErrorType.notConfigured,
        'AI не настроен. Добавь ключ OpenCode Go в '
        'lib/core/config/ai_secrets.dart или укажи его в настройках AI.',
      );
    }

    final uri = Uri.parse('$_baseUrl/chat/completions');
    final headers = <String, String>{
      'Authorization': 'Bearer $key',
      'Content-Type': 'application/json',
      'User-Agent': AiConfig.userAgent,
      'x-opencode-session': AiConfig.sessionId,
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
