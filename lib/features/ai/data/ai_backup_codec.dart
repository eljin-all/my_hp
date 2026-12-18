import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/backup/backup_codec.dart';
import 'package:project_hp/core/time/clock.dart';

class AiBackupCodec extends BackupSectionCodec {
  AiBackupCodec(this._clock);

  final Clock _clock;

  @override
  Future<Map<String, dynamic>> export(Transaction txn) async {
    return {
      'ai_conversations': await BackupCodecUtils.table(
        txn,
        'ai_conversations',
        orderBy: 'updated_at DESC',
      ),
      'ai_messages': await BackupCodecUtils.table(
        txn,
        'ai_messages',
        orderBy: 'created_at ASC, rowid ASC',
      ),
    };
  }

  @override
  Future<void> clear(Transaction txn) async {
    await txn.delete('ai_messages');
    await txn.delete('ai_conversations');
  }

  @override
  Future<void> restore(Transaction txn, Map<String, dynamic> data) async {
    final conversations = data['ai_conversations'];
    if (conversations is List) {
      for (final item in conversations.whereType<Map>()) {
        final id = (item['id'] ?? '').toString();
        if (id.isEmpty) continue;
        final now = _clock.now().toIso8601String();
        await txn.insert('ai_conversations', {
          'id': id,
          'title': (item['title'] ?? 'Диалог').toString(),
          'created_at': (item['created_at'] ?? now).toString(),
          'updated_at': (item['updated_at'] ?? now).toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }

    final messages = data['ai_messages'];
    if (messages is List) {
      final conversationIds = (await txn.query(
        'ai_conversations',
        columns: ['id'],
      )).map((row) => row['id'] as String).toSet();
      for (final item in messages.whereType<Map>()) {
        final id = (item['id'] ?? '').toString();
        final conversationId = (item['conversation_id'] ?? '').toString();
        if (id.isEmpty ||
            conversationId.isEmpty ||
            !conversationIds.contains(conversationId)) {
          continue;
        }
        final role = item['role'] == 'user' ? 'user' : 'assistant';
        final status = switch (item['status']) {
          'sending' => 'sending',
          'error' => 'error',
          'cancelled' => 'cancelled',
          _ => 'sent',
        };
        final metaRaw = item['meta_json'];
        await txn.insert('ai_messages', {
          'id': id,
          'conversation_id': conversationId,
          'role': role,
          'text': (item['text'] ?? '').toString(),
          'status': status,
          'meta_json': metaRaw?.toString(),
          'created_at': (item['created_at'] ?? _clock.now().toIso8601String())
              .toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
  }
}
