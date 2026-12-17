# My HP

Личный дневник здоровья для iOS и Android: HP, 3D-системы организма, история, профиль с аватаром и AI-ассистент, который превращает свободное описание дня в записи трекера.

> Это pet-проект, а не медицинское приложение. HP — игровая метрика, AI может ошибаться, данные не заменяют врача.

---

## Что внутри

- **Дневник** — настроение, энергия, сон, заметка; последние записи и история HP.
- **HP-система** — максимум зависит от возраста и ИМТ, болезни/травмы вычитают HP, активности возвращают.
- **3D-системы** — 14 GLB-моделей с вариантами `good / mid / bad`; состояние системы считается по выбранным болезням.
- **Профиль** — аватар из галереи, имя, возраст, рост, вес, ИМТ, история HP, выбранные болезни/симптомы/активности, настройки.
- **AI-ассистент** — пользователь пишет «пробежал 5 км, болит голова», AI предлагает добавить «Бег» и «Головная боль» из справочника; пользователь подтверждает.
- **iOS 26 glass UI** — прозрачные glass-карточки, blur, aurora-фон, плавающий tab bar, светлая и тёмная темы.
- **Экстренная помощь** — настраиваемый порог HP, предложение позвонить, экран восстановления.
- **SQLite** — профиль, выбранные записи, дневник, история HP, настройки и AI-чаты хранятся в локальной `my_hp.db`; каталог МКБ-10 — в отдельной предсобранной read-only `catalog.db`.
- **Приватность** — секреты AI в Keychain / Android Keystore, зашифрованный E2E-бэкап (AES-256-GCM + PBKDF2), регистрация и облако не обязательны.

---

## Скриншоты

| Дневник | Системы | AI-ассистент |
|---|---|---|
| ![Дневник](docs/screenshots/03_home.png) | ![Системы](docs/screenshots/07_systems.png) | ![AI](docs/screenshots/14_ai_suggestions.png) |

| Профиль | 3D-система | Тёмная тема |
|---|---|---|
| ![Профиль](docs/screenshots/15_profile.png) | ![3D](docs/screenshots/20_system_latest.png) | ![Тёмная тема](docs/screenshots/22_home_chart.png) |

---

## Стек

| Компонент | Решение |
|---|---|
| Flutter | 3.50+ / Dart 3.11+ |
| Состояние | Riverpod 2.6 (без codegen) |
| Хранение | `sqflite` (SQLite) + миграция из SharedPreferences |
| Каталог | предсобранная `assets/databases/catalog.db` (15 043 болезни, 64 травмы, 13 активностей) |
| 3D | `model_viewer_plus` 1.10.0 (`good/mid/bad`) |
| AI | доменный слой + use case, прямой OpenCode Go в dev, AI-прокси в prod |
| Сеть | `http` (JSON + SSE-стриминг, ретраи, отмена) |
| Секреты | `flutter_secure_storage` |
| Шифрование бэкапа | `cryptography` (AES-256-GCM, PBKDF2-HMAC-SHA256) |
| Файлы | `file_picker`, `share_plus`, `path_provider` |
| Аватар | `image_picker` |
| Звонки | `url_launcher` |

---

## Быстрый запуск (Windows + Android-эмулятор)

Нужны:

- Flutter 3.50+
- Android SDK: platform 36, build-tools 36, NDK 28.2, emulator
- JDK 24
- AVD `my_hp`

Пути к SDK и JDK задаются в `scripts/env.ps1`.

Запуск:

```powershell
.\scripts\run_android.ps1
```

Скрипт поднимет эмулятор `my_hp`, соберёт приложение и запустит его.

Проверки (анализатор + все тесты):

```powershell
.\scripts\test.ps1
```

Сборка production APK (через AI-прокси, без ключа в APK):

```powershell
.\scripts\build_apk.ps1 -ProxyUrl 'https://your-proxy.example.com'
```

Без `-ProxyUrl` используется значение `AI_PROXY_URL` по умолчанию (`http://10.0.2.2:8787` — хост для Android-эмулятора). Результат: `apk/my_hp_v2.apk` и `apk/my_hp_no_key.apk`.

> iOS-сборка возможна только на macOS с Xcode. Папка `ios/` уже сгенерирована, `Info.plist` настроен для выбора фото.

---

## Архитектура

```
lib/
├── main.dart
├── core/
│   ├── app/                 # MainScreen, RootGate
│   ├── backup/              # шифрованный E2E-бэкап и транспорт файла
│   ├── config/              # AI config + локальные секреты (gitignored)
│   ├── data/                # SettingsRepository
│   ├── database/            # AppDatabase (sqflite) + миграция SharedPreferences
│   ├── di/                  # Riverpod-провайдеры репозиториев
│   ├── presentation/widgets # glass UI, bottom nav
│   ├── security/            # SecureSecretStore (flutter_secure_storage)
│   ├── theme/               # светлая/тёмная тема
│   └── utils/               # диалоги, плюрализация, кэш строк
└── features/
    ├── ai/
    │   ├── data/            # DirectOpenCodeClient, ProxyAiClient, SSE-транспорт, AiChatRepository
    │   ├── domain/          # entities, contracts, CatalogRetriever, ContextBuilder, PromptBuilder, Validator, SendAiMessage
    │   └── presentation/    # AiChatController, AiAssistantScreen, Riverpod-провайдеры
    ├── catalog/             # CatalogDatabase (assets), CatalogRepository, SelectionRepository, matcher, экраны
    ├── diary/               # DiaryRepository, DiaryNotifier, sheet
    ├── emergency/           # EmergencyRepository, звонок
    ├── home/                # HomeTab, HealthCard
    ├── hp/                  # HealthState, HpService, HpRepository, DeadScreen, график
    ├── onboarding/
    ├── profile/             # ProfileRepository, UserNotifier, экран профиля, AI settings, backup UI
    └── systems/             # системы организма и 3D-просмотр
```

### Поток данных

```
Onboarding/Profile → ProfileRepository → my_hp.db (SQLite)
        ↓
SelectionRepository (болезни/симптомы/активности + параметры)
        ↓
healthStateProvider → HealthState.recalculate → HpService (чистый расчёт)
        ↓
дневник, 3D-системы, профиль, экстренный порог, история HP
```

- Каталог болезней не загружается в память: поиск, фильтры по системе/полу и резолв идут SQL-запросами к `catalog.db`.
- `HealthState` хранит только выбранные пользователем записи (типизированные `Disease`, `Trauma`, `Activity`).
- Старые данные из SharedPreferences автоматически переносятся в SQLite при первом запуске (профиль, выбранные записи с параметрами, дневник, история HP, тема, экстренные настройки, бонус восстановления).

### HP

- База по возрасту: 70 / 90 / 100 / 90 / 70.
- ИМТ вне 18.5–24.9 → −10% максимума.
- Болезнь: `hp * param / scale`.
- Травма: фиксированная или `minus_hp * param / scale`.
- Активность: `plus_hp * частота / 7`.
- Итог всегда `1..maxHp`; после «восстановления» действует нижняя граница 10 HP на 24 часа.

---

## AI: архитектура и подключение

### Слои

- **Domain**: `AiContext`, `AiResult`, `AiSuggestion`, `AiMessage`, `AiConversation`, контракт `AiClient`, `AiCancellationToken`, `AiException`.
- **Services/use cases**:
  - `CatalogRetriever` — релевантные кандидаты и резолв болезней через SQLite-каталог;
  - `AiContextBuilder` — профиль, HP, выбранные записи, последние записи дневника, кандидаты каталога;
  - `AiPromptBuilder` — версионируемый системный промпт (`my_hp_assistant_v3`) и описание JSON-схемы;
  - `AiResponseValidator` — строгий разбор JSON: только записи из каталога, кламп параметров по шкалам, фильтр классов МКБ-10 (`R/S–T/V–Y/Z` не болезни), лимит урона «возможных болезней», дедупликация;
  - `SendAiMessage` — сценарий запроса и офлайн-фолбэк по справочнику.
- **Data**:
  - `DirectOpenCodeClient` — dev-режим, прямой OpenAI-совместимый запрос к OpenCode Go;
  - `ProxyAiClient` — production-режим через собственный прокси, без ключа в APK;
  - общий `OpenAiTransport`: SSE-стриминг, ретраи с backoff на сетевых/5xx ошибках, fallback без `response_format` при 400, отмена активного HTTP-клиента;
  - `AiChatRepository` — история диалогов и сообщений в SQLite (`ai_conversations`, `ai_messages`), метаданные предложений в `meta_json`.
- **Presentation**: `AiChatController` (стриминг, отмена, повтор, офлайн-фолбэк, память + SQLite) и `AiAssistantScreen` без изменения привычного UX.

### Dev: прямой ключ

Ключ лежит отдельно от кода и не попадает в git:

```
lib/core/config/ai_secrets.dart      ← сюда вставить ключ (gitignored)
lib/core/config/ai_config.dart       ← endpoint, модель, таймаут
```

```powershell
.\scripts\open_ai_secrets.ps1
```

Также ключ можно указать в UI: **Профиль → AI-ассистент** — он сохранится в защищённом хранилище устройства (Keychain / Android Keystore), а не в файлах проекта. В dev работает прямое подключение к OpenCode Go.

### Prod: AI-прокси без ключа в APK

В release `AI_USE_PROXY=true` по умолчанию, а `AiConfig.directApiKey` всегда пустой — ключ провайдера в бинарник не попадает. Приложение шлёт запросы на прокси из `server/ai_proxy` (Node.js 18+, без зависимостей, OpenAI-совместимый, поддерживает SSE-стриминг, rate limit, лимит размера тела, таймаут и опциональный Bearer-токен).

```powershell
cd server/ai_proxy
Copy-Item .env.example .env
# заполнить OPENCODE_API_KEY (и при необходимости AI_PROXY_TOKEN)
node server.js
```

Подробности — в `server/ai_proxy/README.md`. Сборка:

```powershell
flutter build apk --release `
  --dart-define=AI_USE_PROXY=true `
  --dart-define=AI_PROXY_URL=https://your-proxy.example.com
```

Если на прокси включён `AI_PROXY_TOKEN`, токен задаётся в **Профиль → AI-ассистент → Токен AI-прокси** и хранится в защищённом хранилище.

### Правила и надёжность

- AI не ставит диагнозы и не меняет HP. Он только предлагает записи **из каталога**, а HP считает детерминированный `HpService`.
- По симптомам AI может показать блок «Возможные болезни» — это гипотезы с оговоркой «не диагноз», которые пользователь добавляет только сам.
- Для одного лёгкого симптома без красных флагов урон возможной болезни ограничен 10 HP, для более сложной картины — 20 HP; при красных флагах лимит ослабляется.
- Если AI недоступен/не настроен/отменён/вернул ошибку, работает локальный поиск по справочнику; приложение не ломается без сети. Запрос можно отменить кнопкой «Остановить».
- История чатов хранится локально в SQLite с метаданными предложений; при перезапуске последний диалог восстанавливается.
- Промпты версионируются (`AiPromptBuilder.version`), а детерминированные eval-тесты лежат в `test/ai_eval_test.dart`.
- В AI отправляется только текст пользователя, минимальный контекст профиля, последние записи дневника и релевантные кандидаты каталога.

---

## Приватность и бэкап

- Регистрация и аккаунт не нужны — приложение local-first.
- Секреты AI и токены прокси хранятся в `flutter_secure_storage` (Keychain / Android Keystore).
- **Профиль → Данные и приватность**:
  - **Экспортировать бэкап** — создаёт файл `my_hp_backup_*.myhp` с зашифрованным E2E-конвертом (AES-256-GCM, ключ из пароля через PBKDF2-HMAC-SHA256, 120 000 итераций, случайные salt/nonce) и открывает системное меню «Поделиться». Внутри — профиль с аватаром, настройки, выбранные записи с параметрами, дневник, история HP, AI-диалоги и сообщения. Ключи из защищённого хранилища в файл не попадают.
  - **Импортировать бэкап** — выбор файла, ввод пароля, подтверждение и атомарная замена локальных данных в SQLite. Неверный пароль/повреждённый файл дают понятную ошибку и не меняют данные.
- Пароль нигде не сохраняется — без него восстановить бэкап нельзя. Формат конверта расширяем: облачную синхронизацию можно добавить как ещё один `BackupTransport`, не меняя шифрование (сервер видит только шифротекст).

---

## Данные

- `assets/databases/catalog.db` — предсобранная read-only база каталога: таблицы `meta`, `diseases` (15 043 записи), `traumas` (64), `activities` (13), индексы по `name_lower`, `code_lower`, `system`, `gender`. При первом открытии копируется из ассетов в приватную папку БД.
- `assets/databases/diseases.csv`, `traumas.csv`, `activities.csv` — исходные CSV для генерации каталога (первая строка — уже данные, без заголовка).
- Пересобрать `catalog.db` после изменения CSV:

```powershell
python tools/build_catalog_db.py
```

- `assets/systems/*/model.glb` — 3D-модели с вариантами `good`, `mid`, `bad`.
- `assets/systems/*/preview.png` — превью для сетки.

HP-значения — авторская игровая шкала 5–70. Старые 606 записей сохранили свои HP и системы без изменений. Для новых рубрик МКБ-10 HP и система подобраны с опорой на средние по системам и старые значения, а подкоды наследуют рубрику; для `_f`/`_m` и глав «Беременность»/«Мочеполовая система» сделаны отдельные варианты.

---

## Проверки

```powershell
flutter analyze
flutter test
```

Покрыто (**53 Flutter-теста**):

- расчёт HP, ИМТ, клампы параметров, фиксированные травмы, бонус восстановления, `systemPercent` (`hp_service_test.dart`);
- поиск и локальные подсказки каталога (`catalog_matcher_test.dart`);
- SQLite-каталог: запросы, фильтры, пол `_f`/`_m`, поиск по коду с точкой `G43.0`, экранирование LIKE-шаблонов, резолв по коду/названию, обновление `catalog.db` при смене версии (`catalog_repository_test.dart`);
- миграция SharedPreferences → SQLite (включая повреждённый JSON), репозитории, параллельный выбор записей, история HP, экстренные настройки, шифрованный бэкап туда-обратно, пустой/чужой бэкап (`app_database_test.dart`);
- AI eval: версия промпта и JSON-схема, контекст из SQLite, валидатор ответов (включая странные типы и markdown-обёртку), фильтр возможных болезней и лимиты HP, офлайн-фолбэк, сериализация метаданных (`ai_eval_test.dart`);
- AI транспорт: обычный JSON, SSE-стриминг, ретраи 5xx, fallback без `response_format`, ошибки ключа/401/429, отмена, прокси-клиент (`ai_transport_test.dart`);
- `AiChatController`: защита от двойной отправки, отмена, офлайн-фолбэк, восстановление истории, повтор запроса (`ai_chat_controller_test.dart`);
- онбординг (`widget_test.dart`).

Прокси проверяется отдельно:

```bash
cd server/ai_proxy
npm test
```

---

## Ограничения

- 3D на iOS/Android/Web; на Windows/Linux/macOS `model_viewer_plus` не поддерживается.
- Нет обязательной облачной синхронизации: данные живут на устройстве, перенос — через зашифрованный бэкап.
- В dev-режиме ключ в клиенте можно извлечь; для публичной сборки используйте AI-прокси (release-сборка уже настроена на него).
- Медицинские значения HP — игровая эвристика, не клиническая шкала.
