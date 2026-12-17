import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

class BackupException implements Exception {
  final String message;

  const BackupException(this.message);

  @override
  String toString() => message;
}

/// Шифрование бэкапа на устройстве: AES-256-GCM + PBKDF2-HMAC-SHA256.
///
/// Формат конверта — JSON с base64-полями. Сервер/облако (если появится)
/// видит только этот конверт, поэтому резервная копия остаётся E2E.
class BackupCipher {
  static const String envelopeFormat = 'my_hp_e2e_backup';
  static const int envelopeVersion = 1;
  static const String kdfName = 'pbkdf2-hmac-sha256';
  static const int kdfIterations = 120000;
  static const String cipherName = 'aes-256-gcm';

  final AesGcm _aes = AesGcm.with256bits();
  final Random _random = Random.secure();

  Future<String> encryptJson(
    Map<String, dynamic> payload,
    String passphrase,
  ) async {
    if (passphrase.isEmpty) {
      throw const BackupException('Пароль не может быть пустым.');
    }
    final salt = _randomBytes(16);
    final nonce = _randomBytes(_aes.nonceLength);
    final key = await _deriveKey(passphrase, salt);
    final plainBytes = utf8.encode(jsonEncode(payload));
    final box = await _aes.encrypt(
      plainBytes,
      secretKey: key,
      nonce: nonce,
    );
    final envelope = <String, dynamic>{
      'format': envelopeFormat,
      'version': envelopeVersion,
      'kdf': kdfName,
      'iterations': kdfIterations,
      'cipher': cipherName,
      'created_at': DateTime.now().toIso8601String(),
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'cipher_text': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
    return jsonEncode(envelope);
  }

  Future<Map<String, dynamic>> decryptJson(
    String envelopeJson,
    String passphrase,
  ) async {
    if (passphrase.isEmpty) {
      throw const BackupException('Пароль не может быть пустым.');
    }
    Map<String, dynamic> envelope;
    try {
      final decoded = jsonDecode(envelopeJson);
      if (decoded is! Map) throw const FormatException();
      envelope = Map<String, dynamic>.from(decoded);
    } catch (_) {
      throw const BackupException('Файл не является бэкапом My HP.');
    }
    if (envelope['format'] != envelopeFormat) {
      throw const BackupException('Файл не является зашифрованным бэкапом My HP.');
    }
    final version = (envelope['version'] as num?)?.toInt();
    if (version != envelopeVersion) {
      throw const BackupException('Неподдерживаемая версия бэкапа.');
    }
    if (envelope['kdf'] != kdfName || envelope['cipher'] != cipherName) {
      throw const BackupException('Неподдерживаемый алгоритм шифрования бэкапа.');
    }

    try {
      final salt = base64Decode(envelope['salt'] as String);
      final nonce = base64Decode(envelope['nonce'] as String);
      final cipherText = base64Decode(envelope['cipher_text'] as String);
      final macBytes = base64Decode(envelope['mac'] as String);
      final rawIterations =
          (envelope['iterations'] as num?)?.toInt() ?? kdfIterations;
      final iterations = rawIterations.clamp(10000, 600000).toInt();
      final key = await _deriveKey(passphrase, salt, iterations: iterations);
      final clearBytes = await _aes.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: key,
      );
      final decoded = jsonDecode(utf8.decode(clearBytes));
      if (decoded is! Map) {
        throw const FormatException();
      }
      return Map<String, dynamic>.from(decoded);
    } on BackupException {
      rethrow;
    } catch (_) {
      throw const BackupException(
        'Неверный пароль или повреждённый файл бэкапа.',
      );
    }
  }

  Future<SecretKey> _deriveKey(
    String passphrase,
    List<int> salt, {
    int iterations = kdfIterations,
  }) async {
    final pbkdf2 = Pbkdf2.hmacSha256(
      iterations: iterations,
      bits: 256,
    );
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  List<int> _randomBytes(int length) {
    return List<int>.generate(length, (_) => _random.nextInt(256));
  }
}
