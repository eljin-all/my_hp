import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'package:project_hp/core/files/file_sharer.dart';

class PickedBackupFile {
  final String name;
  final Uint8List bytes;

  const PickedBackupFile({required this.name, required this.bytes});
}

/// Транспорт для E2E-бэкапа. По умолчанию — локальный файл/системное
/// «Поделиться»: облако и регистрация не требуются, а наружу уходит только
/// зашифрованный конверт. Реализацию можно заменить на облачную.
abstract class BackupTransport {
  Future<void> shareEncryptedBackup(
    Uint8List bytes, {
    required String fileName,
  });

  Future<PickedBackupFile?> pickEncryptedBackup();
}

class LocalShareBackupTransport implements BackupTransport {
  LocalShareBackupTransport({FileSharer? fileSharer})
      : _fileSharer = fileSharer ?? LocalFileSharer();

  final FileSharer _fileSharer;

  @override
  Future<void> shareEncryptedBackup(
    Uint8List bytes, {
    required String fileName,
  }) async {
    await _fileSharer.shareBytes(
      bytes,
      fileName: fileName,
      mimeType: 'application/json',
      subject: 'My HP — зашифрованный бэкап',
    );
  }

  @override
  Future<PickedBackupFile?> pickEncryptedBackup() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Выберите зашифрованный бэкап My HP',
      type: FileType.any,
    );
    if (files.isEmpty) return null;
    final picked = files.first;
    final bytes = await picked.readAsBytes();
    return PickedBackupFile(name: picked.name, bytes: bytes);
  }
}
