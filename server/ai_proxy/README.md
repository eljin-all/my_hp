# My HP AI Proxy

Маленький OpenAI-совместимый прокси для production-сборок My HP. Нужен, чтобы
ключ OpenCode Go не попадал в APK/IPA: приложение отправляет запрос на прокси,
а прокси добавляет серверный ключ и прокидывает ответ (включая SSE-стриминг).

## Запуск

Нужен Node.js 18+ (используется встроенный `fetch`).

```powershell
cd server/ai_proxy
Copy-Item .env.example .env
# отредактируйте .env: OPENCODE_API_KEY, при необходимости AI_PROXY_TOKEN
$env:OPENCODE_API_KEY = "..."
$env:AI_PROXY_TOKEN = "..."   # опционально
node server.js
```

Переменные окружения также можно передать без `.env` (например, в Docker или
systemd). Файл `.env` и любые секреты не коммитятся.

Проверка:

```bash
curl http://localhost:8787/health
npm test   # health, auth, JSON, SSE-стриминг и фильтр моделей
```

## Эндпоинты

- `GET /health` — состояние (`configured`, `authRequired`, `model`).
- `POST /v1/chat/completions` (и алиас `/chat/completions`) — проксирует
  `{ model, messages, temperature, max_tokens, response_format, stream }`.
  Поддерживает обычный JSON и `text/event-stream` (SSE-стриминг).
  Если задан `AI_PROXY_TOKEN`, требуется заголовок `Authorization: Bearer ...`.

Встроены лимит размера тела, таймаут upstream, отмена запроса при обрыве
клиента, ограничение списка моделей и простой per-IP rate limit.

## Подключение приложения

Android-эмулятор видит хост-машину как `10.0.2.2` — это значение по умолчанию
для `AI_PROXY_URL` в debug/proxy-режиме.

Dev (прямой запрос, ключ локально в `lib/core/config/ai_secrets.dart`):

```powershell
flutter run
```

Prod / proxy-сборка без ключа в APK:

```powershell
flutter build apk --release `
  --dart-define=AI_USE_PROXY=true `
  --dart-define=AI_PROXY_URL=https://your-proxy.example.com
```

В release `AI_USE_PROXY` уже `true` по умолчанию, а `AiConfig.directApiKey`
всегда возвращает пустую строку — ключ OpenCode Go в release-бинарь не
попадает. Если на прокси включён `AI_PROXY_TOKEN`, токен можно ввести в
приложении: Профиль → AI-ассистент → «Токен AI-прокси». Он хранится в
защищённом хранилище устройства (Keychain / Android Keystore).

## Безопасность

- Ключ провайдера — только в переменных окружения сервера.
- Пользовательские данные (дневник, профиль, сообщения) прокси не хранит;
  логи не содержат тексты запросов.
- При публикации в интернет ставьте прокси за HTTPS и включите
  `AI_PROXY_TOKEN` (или другую аутентификацию на шлюзе).
