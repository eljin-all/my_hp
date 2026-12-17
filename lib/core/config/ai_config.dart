import 'package:flutter/foundation.dart';

import 'package:project_hp/core/config/ai_secrets.dart';

/// Конфигурация AI-транспорта.
///
/// В debug по умолчанию используется прямой запрос к OpenCode Go с ключом
/// из `lib/core/config/ai_secrets.dart` (или `--dart-define`).
/// В release ключ в APK не попадает: используется `ProxyAiClient`
/// (`AI_USE_PROXY=true` по умолчанию в release, URL задаётся `AI_PROXY_URL`).
class AiConfig {
  static const bool useProxy = bool.fromEnvironment(
    'AI_USE_PROXY',
    defaultValue: kReleaseMode,
  );

  /// OpenAI-совместимый endpoint OpenCode Go.
  static const String directBaseUrl = String.fromEnvironment(
    'OPENCODE_BASE_URL',
    defaultValue: 'https://opencode.ai/inference/go/openai/v1',
  );

  /// Базовый URL собственного AI-прокси (см. `server/ai_proxy`).
  static const String proxyBaseUrl = String.fromEnvironment(
    'AI_PROXY_URL',
    defaultValue: 'http://10.0.2.2:8787',
  );

  /// Модель OpenCode Go. Можно поменять на другую из списка Go.
  static const String model = String.fromEnvironment(
    'OPENCODE_MODEL',
    defaultValue: 'deepseek-v4.1-flash',
  );

  /// Ключ для прямого режима: `--dart-define`, затем `ai_secrets.dart`.
  /// В release всегда пустой, чтобы ключ не попал в prod APK.
  static String get directApiKey {
    if (useProxy || kReleaseMode) return '';
    const fromEnv = String.fromEnvironment('OPENCODE_API_KEY');
    if (fromEnv.isNotEmpty) return fromEnv;
    return openCodeApiKey;
  }

  static bool get hasCompiledDirectKey {
    final key = directApiKey.trim();
    return key.isNotEmpty && !key.startsWith('PASTE') && key != 'YOUR_KEY';
  }

  static String get baseUrl => useProxy ? proxyBaseUrl : directBaseUrl;

  static String get backendLabel => useProxy ? 'AI-прокси' : 'OpenCode Go';

  static const String userAgent = 'MyHP/2.0 (Flutter; iOS/Android)';

  /// Идентификатор сессии на один запуск приложения.
  static final String sessionId =
      'ses_myhp_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  static const Duration timeout = Duration(seconds: 30);

  static const int maxRetries = 2;

  static const String secretsPath = 'lib/core/config/ai_secrets.dart';
}
