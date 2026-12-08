import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/emergency_service.dart';

class EmergencySettings {
  final bool enabled;
  final String phone;
  final int threshold;

  const EmergencySettings({
    required this.enabled,
    required this.phone,
    required this.threshold,
  });
}

final emergencySettingsProvider = FutureProvider<EmergencySettings>((ref) async {
  final enabled = await EmergencyService.isCallEnabled();
  final phone = await EmergencyService.getPhoneNumber();
  final threshold = await EmergencyService.getThreshold();
  return EmergencySettings(
    enabled: enabled,
    phone: phone,
    threshold: threshold,
  );
});
