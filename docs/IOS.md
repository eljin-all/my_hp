# iOS

Проект уже содержит папку `ios/`, но собрать и запустить его можно только на macOS с Xcode.

## Что сделать на Mac

1. Установить Flutter stable (3.50+) и Xcode.
2. Выполнить:

```bash
flutter pub get
cd ios
pod install
cd ..
flutter run -d "iPhone 15"
```

Если CocoaPods не используется (Flutter 3.50+ может собирать через Swift Package Manager), `pod install` можно пропустить.

## Уже настроено

- `CFBundleDisplayName` = `My HP`.
- `NSPhotoLibraryUsageDescription` и `NSPhotoLibraryAddUsageDescription` для выбора аватара.
- `model_viewer_plus` поддерживает iOS.
- `image_picker`, `url_launcher`, `shared_preferences`, `http` поддерживают iOS.

## Ограничения

- `model_viewer_plus` на iOS показывает модель через WebView; AR-режим может быть недоступен на новых версиях iOS.
- Для App Store нужна политика приватности: приложение отправляет текст в AI и хранит данные локально.
- Для публикации не храни ключ OpenCode Go в приложении — нужен серверный прокси.
