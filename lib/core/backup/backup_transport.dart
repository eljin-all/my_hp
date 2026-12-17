import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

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
  @override
  Future<void> shareEncryptedBackup(
    Uint8List bytes, {
    required String fileName,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'My HP — зашифрованный бэкап',
      ),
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
