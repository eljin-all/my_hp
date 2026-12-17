import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_message.dart';

/// Готовит историю текущего диалога для запроса к AI:
/// только отправленные сообщения, последние реплики, с ограничением длины.
class AiDialogueHistory {
  static const int maxMessages = 8;
  static const int maxMessageChars = 1200;
  static const int maxTotalChars = 6000;

  static List<AiRequestMessage> fromMessages(List<AiMessage> messages) {
    final usable = messages
        .where(
          (message) =>
              message.status == AiMessageStatus.sent &&
              message.text.trim().isNotEmpty,
        )
        .toList();
    if (usable.isEmpty) return const [];

    final recent = usable.length > maxMessages
        ? usable.sublist(usable.length - maxMessages)
        : usable;
    final reversed = <AiRequestMessage>[];
    var total = 0;
    for (final message in recent.reversed) {
      final role = message.role == AiMessageRole.user ? 'user' : 'assistant';
      var content = message.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (content.isEmpty) continue;
      if (content.length > maxMessageChars) {
        content = '${content.substring(0, maxMessageChars).trim()}…';
      }
      final remaining = maxTotalChars - total;
      if (remaining < 80) break;
      if (content.length > remaining) {
        content = '${content.substring(0, remaining).trim()}…';
      }
      reversed.add(AiRequestMessage(role: role, content: content));
      total += content.length;
    }
    final result = reversed.reversed.toList();
    while (result.isNotEmpty && result.first.role != 'user') {
      result.removeAt(0);
    }
    return result;
  }
}
