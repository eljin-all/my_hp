/// Dev-секреты AI. Скопируй этот файл в
/// `lib/core/config/ai_secrets.dart` и вставь ключ OpenCode Go
/// (или выполни `.\scripts\open_ai_secrets.ps1`).
///
/// Ключ создаётся в OpenCode Console:
/// https://opencode.ai/console
///
/// Файл `lib/core/config/ai_secrets.dart` добавлен в .gitignore и не должен
/// попадать в git. В release-сборке он не используется: приложение ходит
/// через собственный AI-прокси (см. `server/ai_proxy`).
const String openCodeApiKey = '';
