enum AiMessageRole { user, assistant }

enum AiMessageStatus { sending, sent, error, cancelled }

class AiMessage {
  final String id;
  final String conversationId;
  final AiMessageRole role;
  final String text;
  final AiMessageStatus status;
  final DateTime createdAt;
  final String? metaJson;

  const AiMessage({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.text,
    required this.status,
    required this.createdAt,
    this.metaJson,
  });

  AiMessage copyWith({
    String? text,
    AiMessageStatus? status,
    String? metaJson,
  }) {
    return AiMessage(
      id: id,
      conversationId: conversationId,
      role: role,
      text: text ?? this.text,
      status: status ?? this.status,
      createdAt: createdAt,
      metaJson: metaJson ?? this.metaJson,
    );
  }

  factory AiMessage.fromDb(Map<String, Object?> row) {
    return AiMessage(
      id: row['id'] as String,
      conversationId: row['conversation_id'] as String,
      role: row['role'] == 'user' ? AiMessageRole.user : AiMessageRole.assistant,
      text: row['text'] as String? ?? '',
      status: switch (row['status']) {
        'sending' => AiMessageStatus.sending,
        'error' => AiMessageStatus.error,
        'cancelled' => AiMessageStatus.cancelled,
        _ => AiMessageStatus.sent,
      },
      createdAt:
          DateTime.tryParse(row['created_at'] as String? ?? '') ?? DateTime.now(),
      metaJson: row['meta_json'] as String?,
    );
  }

  String get roleName => role == AiMessageRole.user ? 'user' : 'assistant';
  String get statusName => status.name;
}
