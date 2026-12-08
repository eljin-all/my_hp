import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class EmergencyService {
  static const _keyCallEnabled = 'call_ambulance';
  static const _keyPhone = 'ambulance_phone';
  static const _keyThreshold = 'critical_threshold';

  static Future<bool> isCallEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyCallEnabled) ?? false;
  }

  static Future<String> getPhoneNumber() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyPhone) ?? '';
  }

  static Future<int> getThreshold() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyThreshold) ?? 30;
  }

  static Future<void> saveSettings({
    required bool enabled,
    required String phone,
    required int threshold,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyCallEnabled, enabled);
    await prefs.setString(_keyPhone, phone);
    await prefs.setInt(_keyThreshold, threshold);
  }

  static Future<bool> makeEmergencyCall() async {
    final phone = await getPhoneNumber();
    if (phone.isEmpty) return false;
    final uri = Uri.parse('tel:$phone');
    try {
      final canLaunch = await canLaunchUrl(uri);
      if (!canLaunch) return false;
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return true;
    } catch (_) {
      return false;
    }
  }
}
