import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/features/ai/domain/entities/ai_conversation.dart';
import 'package:project_hp/features/ai/domain/entities/ai_message.dart';

class AiChatRepository {
  AiChatRepository(this._database);

  final AppDatabase _database;

  static int _idCounter = 0;

  static String newId(String prefix) {
    _idCounter++;
    final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '${prefix}_${ts}_$_idCounter';
  }

  Future<Database> get _db => _database.database;

  Future<AiConversation?> latestConversation() async {
    final db = await _db;
    final rows = await db.query(
      'ai_conversations',
      orderBy: 'updated_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _conversationFromRow(rows.first);
  }

  Future<AiConversation> createConversation({String title = 'Новый диалог'}) async {
    final db = await _db;
    final now = DateTime.now();
    final conversation = AiConversation(
      id: newId('conv'),
      title: title,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert('ai_conversations', {
      'id': conversation.id,
      'title': conversation.title,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });
    return conversation;
  }

  Future<void> touchConversation(String id, {String? firstMessage}) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    if (firstMessage != null && firstMessage.trim().isNotEmpty) {
      final rows = await db.query(
        'ai_conversations',
        columns: ['title'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      final currentTitle = rows.isEmpty ? null : rows.first['title'] as String?;
      if (currentTitle == null || currentTitle == 'Новый диалог') {
        final normalized = firstMessage.trim().replaceAll(RegExp(r'\s+'), ' ');
        final title = normalized.length > 48
            ? '${normalized.substring(0, 48)}…'
            : normalized;
        await db.update(
          'ai_conversations',
          {'title': title, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [id],
        );
        return;
      }
    }
    await db.update(
      'ai_conversations',
      {'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<AiMessage>> messagesFor(String conversationId) async {
    final db = await _db;
    final rows = await db.query(
      'ai_messages',
      where: 'conversation_id = ?',
      whereArgs: [conversationId],
      orderBy: 'created_at ASC, rowid ASC',
    );
    return rows.map(AiMessage.fromDb).toList();
  }

  Future<void> addMessage(AiMessage message) async {
    final db = await _db;
    await db.insert(
      'ai_messages',
      {
        'id': message.id,
        'conversation_id': message.conversationId,
        'role': message.roleName,
        'text': message.text,
        'status': message.statusName,
        'meta_json': message.metaJson,
        'created_at': message.createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateMessage({
    required String id,
    String? text,
    AiMessageStatus? status,
    String? metaJson,
  }) async {
    final db = await _db;
    final values = <String, Object?>{};
    if (text != null) values['text'] = text;
    if (status != null) values['status'] = status.name;
    if (metaJson != null) values['meta_json'] = metaJson;
    if (values.isEmpty) return;
    await db.update('ai_messages', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearAll() async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('ai_messages');
      await txn.delete('ai_conversations');
    });
  }

  AiConversation _conversationFromRow(Map<String, Object?> row) {
    final createdAt =
        DateTime.tryParse(row['created_at'] as String? ?? '') ?? DateTime.now();
    final updatedAt =
        DateTime.tryParse(row['updated_at'] as String? ?? '') ?? createdAt;
    return AiConversation(
      id: row['id'] as String,
      title: row['title'] as String? ?? 'Диалог',
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
