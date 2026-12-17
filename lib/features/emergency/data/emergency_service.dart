import 'package:url_launcher/url_launcher.dart';

class EmergencyService {
  static Future<bool> makeEmergencyCall(String phone) async {
    final normalized = phone.trim();
    if (normalized.isEmpty) return false;
    final uri = Uri.parse('tel:$normalized');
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
