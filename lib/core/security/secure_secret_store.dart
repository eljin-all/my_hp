import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Хранилище секретов и токенов в Keychain / Android Keystore.
///
/// Используется для пользовательского ключа OpenCode Go, токена AI-прокси
/// и других чувствительных значений, которые не должны лежать в SQLite
/// или SharedPreferences в открытом виде.
class SecureSecretStore {
  SecureSecretStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String keyAiApiKey = 'ai_api_key';
  static const String keyAiProxyToken = 'ai_proxy_token';

  Future<String?> read(String key) async {
    try {
      final value = await _storage.read(key: key);
      if (value == null || value.trim().isEmpty) return null;
      return value;
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String key, String? value) async {
    try {
      if (value == null || value.trim().isEmpty) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value.trim());
      }
    } catch (_) {
      // На платформах без secure storage не ломаем приложение.
    }
  }

  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }
}
