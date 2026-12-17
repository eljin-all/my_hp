import 'package:project_hp/core/data/settings_repository.dart';
import 'package:project_hp/features/emergency/domain/entities/emergency_settings.dart';

class EmergencyRepository {
  EmergencyRepository(this._settings);

  final SettingsRepository _settings;

  static const _keyCallEnabled = 'call_ambulance';
  static const _keyPhone = 'ambulance_phone';
  static const _keyThreshold = 'critical_threshold';

  Future<EmergencySettings> getSettings() async {
    final enabled = await _settings.getString(_keyCallEnabled);
    final phone = await _settings.getString(_keyPhone) ?? '';
    final thresholdRaw = await _settings.getString(_keyThreshold);
    return EmergencySettings(
      enabled: enabled == '1' || enabled == 'true',
      phone: phone,
      threshold: int.tryParse(thresholdRaw ?? '') ?? 30,
    );
  }

  Future<void> saveSettings({
    required bool enabled,
    required String phone,
    required int threshold,
  }) async {
    await _settings.setString(_keyCallEnabled, enabled ? '1' : '0');
    await _settings.setString(_keyPhone, phone);
    await _settings.setString(_keyThreshold, threshold.toString());
  }
}
