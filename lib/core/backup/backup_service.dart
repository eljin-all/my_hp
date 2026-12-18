import 'dart:convert';
import 'dart:typed_data';

import 'package:project_hp/core/backup/backup_cipher.dart';
import 'package:project_hp/core/backup/backup_codec.dart';
import 'package:project_hp/core/backup/codecs/core_backup_codec.dart';
import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/core/time/clock.dart';
import 'package:project_hp/features/ai/data/ai_backup_codec.dart';
import 'package:project_hp/features/medications/data/medications_backup_codec.dart';
import 'package:project_hp/features/reminders/data/reminders_backup_codec.dart';
import 'package:project_hp/features/weekly_summary/data/weekly_plan_backup_codec.dart';

class BackupService {
  factory BackupService(
    AppDatabase database, {
    Clock? clock,
    List<BackupSectionCodec>? codecs,
  }) {
    final effectiveClock = clock ?? const SystemClock();
    return BackupService._(
      database,
      effectiveClock,
      codecs ?? _defaultCodecs(effectiveClock),
    );
  }

  BackupService._(this._database, this._clock, this._codecs);

  final AppDatabase _database;
  final Clock _clock;
  final List<BackupSectionCodec> _codecs;
  final BackupCipher _cipher = BackupCipher();

  static const String snapshotFormat = 'my_hp_backup';

  /// Версия внешнего формата снимка.
  static const int snapshotVersion = 1;

  /// Версия схемы данных внутри снимка.
  static const int snapshotSchemaVersion = 2;

  static List<BackupSectionCodec> _defaultCodecs(Clock clock) => [
    CoreBackupCodec(clock),
    AiBackupCodec(clock),
    RemindersBackupCodec(clock),
    MedicationsBackupCodec(clock),
    WeeklyPlanBackupCodec(clock),
  ];

  /// Собирает снимок всех локальных данных и возвращает зашифрованный
  /// E2E-конверт в виде байтов файла.
  Future<Uint8List> exportBytes(String passphrase) async {
    if (passphrase.length < 6) {
      throw const BackupException('Пароль должен быть не короче 6 символов.');
    }
    final snapshot = await _buildSnapshot();
    final envelopeJson = await _cipher.encryptJson(snapshot, passphrase);
    return Uint8List.fromList(utf8.encode(envelopeJson));
  }

  /// Расшифровывает файл и заменяет локальные данные содержимым бэкапа.
  Future<void> importBytes(Uint8List bytes, String passphrase) async {
    if (passphrase.isEmpty) {
      throw const BackupException('Пароль не может быть пустым.');
    }
    String text;
    try {
      text = utf8.decode(bytes);
    } catch (_) {
      throw const BackupException('Файл не является бэкапом My HP.');
    }
    final snapshot = await _cipher.decryptJson(text, passphrase);
    if (snapshot['format'] != snapshotFormat) {
      throw const BackupException('Файл не является бэкапом My HP.');
    }
    final version = (snapshot['version'] as num?)?.toInt();
    if (version != snapshotVersion) {
      throw const BackupException('Неподдерживаемая версия бэкапа.');
    }
    final schemaVersion = (snapshot['schema_version'] as num?)?.toInt() ?? 1;
    if (schemaVersion < 1 || schemaVersion > snapshotSchemaVersion) {
      throw const BackupException('Неподдерживаемая версия данных бэкапа.');
    }
    final dataRaw = snapshot['data'];
    if (dataRaw is! Map) {
      throw const BackupException('Повреждённый бэкап: нет данных.');
    }
    final data = Map<String, dynamic>.from(dataRaw);
    await _applySnapshot(data);
  }

  Future<Map<String, dynamic>> _buildSnapshot() async {
    final db = await _database.database;
    return db.transaction((txn) async {
      final data = <String, dynamic>{};
      for (final codec in _codecs) {
        data.addAll(await codec.export(txn));
      }
      return {
        'format': snapshotFormat,
        'version': snapshotVersion,
        'schema_version': snapshotSchemaVersion,
        'created_at': _clock.now().toIso8601String(),
        'data': data,
      };
    });
  }

  Future<void> _applySnapshot(Map<String, dynamic> data) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final codec in _codecs.reversed) {
        await codec.clear(txn);
      }
      for (final codec in _codecs) {
        await codec.restore(txn, data);
      }
    });
  }
}
