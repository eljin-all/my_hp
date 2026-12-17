import 'package:project_hp/core/database/app_database.dart';

class SettingsRepository {
  SettingsRepository(this._database);

  final AppDatabase _database;

  Future<String?> getString(String key) => _database.getSetting(key);

  Future<void> setString(String key, String value) =>
      _database.setSetting(key, value);

  Future<void> remove(String key) => _database.removeSetting(key);
}
