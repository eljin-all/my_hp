import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/emergency/domain/entities/emergency_settings.dart';

export 'package:project_hp/features/emergency/domain/entities/emergency_settings.dart';

final emergencySettingsProvider =
    FutureProvider<EmergencySettings>((ref) async {
  return ref.watch(emergencyRepositoryProvider).getSettings();
});
