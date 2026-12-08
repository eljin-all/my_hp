import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/user_service.dart';
import '../state/health_state.dart';
import 'diseases_provider.dart';
import 'reference_data_provider.dart';
import 'selected_activities_provider.dart';
import 'selected_traumas_provider.dart';
import 'user_provider.dart';

final healthStateProvider = FutureProvider<HealthState>((ref) async {
  final user = ref.watch(userNotifierProvider).valueOrNull;
  final gender = user?.gender ?? 'male';

  final diseaseIds =
      ref.watch(selectedDiseasesProvider).valueOrNull ?? const <String>[];
  final traumaIds =
      ref.watch(selectedTraumasProvider).valueOrNull ?? const <int>[];
  final activityIds =
      ref.watch(selectedActivitiesProvider).valueOrNull ?? const <int>[];

  final allDiseases = await ref.watch(allDiseasesProvider(gender).future);
  final allTraumas = await ref.watch(allTraumasProvider.future);
  final allActivities = await ref.watch(allActivitiesProvider.future);

  final diseaseParams = <String, double>{};
  for (final id in diseaseIds) {
    final value = await UserService.getDiseaseParam(id);
    if (value != null) diseaseParams[id] = value;
  }

  final traumaParams = <int, double>{};
  for (final id in traumaIds) {
    final value = await UserService.getTraumaParam(id);
    if (value != null) traumaParams[id] = value;
  }

  final activityParams = <int, double>{};
  for (final id in activityIds) {
    final value = await UserService.getActivityParam(id);
    if (value != null) activityParams[id] = value;
  }

  final reviveBonus = await UserService.getReviveBonus();

  final state = HealthState(
    user: user,
    allDiseases: allDiseases,
    allTraumas: allTraumas,
    allActivities: allActivities,
    selectedDiseaseIds: diseaseIds,
    selectedTraumaIds: traumaIds,
    selectedActivityIds: activityIds,
    diseaseParams: diseaseParams,
    traumaParams: traumaParams,
    activityParams: activityParams,
    reviveBonus: reviveBonus,
  );

  return HealthState.recalculate(state);
});
