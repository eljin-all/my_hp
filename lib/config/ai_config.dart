import 'ai_secrets.dart';

class AiConfig {
  /// OpenAI-совместимый endpoint OpenCode Go.
  static const String baseUrl = String.fromEnvironment(
    'OPENCODE_BASE_URL',
    defaultValue: 'https://opencode.ai/inference/go/openai/v1',
  );

  /// Модель OpenCode Go. Можно поменять на другую из списка Go.
  static const String model = String.fromEnvironment(
    'OPENCODE_MODEL',
    defaultValue: 'deepseek-v4.1-flash',
  );

  /// Ключ: сначала из --dart-define, потом из ai_secrets.dart.
  static String get apiKey {
    const fromEnv = String.fromEnvironment('OPENCODE_API_KEY');
    if (fromEnv.isNotEmpty) return fromEnv;
    return openCodeApiKey;
  }

  static bool get isConfigured {
    final key = apiKey.trim();
    return key.isNotEmpty && !key.startsWith('PASTE') && key != 'YOUR_KEY';
  }

  static const String userAgent = 'MyHP/2.0 (Flutter; iOS/Android)';

  /// Идентификатор сессии на один запуск приложения.
  static final String sessionId =
      'ses_myhp_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  static const Duration timeout = Duration(seconds: 30);
}
