import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/catalog/presentation/diseases_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_activities_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_traumas_provider.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/features/profile/presentation/user_provider.dart';

final healthStateProvider = FutureProvider<HealthState>((ref) async {
  final user = ref.watch(userNotifierProvider).valueOrNull;
  final gender = user?.gender ?? 'male';

  final diseaseIds =
      ref.watch(selectedDiseasesProvider).valueOrNull ?? const <String>[];
  final traumaIds =
      ref.watch(selectedTraumasProvider).valueOrNull ?? const <int>[];
  final activityIds =
      ref.watch(selectedActivitiesProvider).valueOrNull ?? const <int>[];

  final selectionRepo = ref.read(selectionRepositoryProvider);
  final catalogRepo = ref.read(catalogRepositoryProvider);
  final hpRepo = ref.read(hpRepositoryProvider);

  final allDiseaseParams = await selectionRepo.getDiseaseParams();
  final allTraumaParams = await selectionRepo.getTraumaParams();
  final allActivityParams = await selectionRepo.getActivityParams();

  final selectedDiseases = await catalogRepo.getDiseasesByIds(
    diseaseIds,
    gender: gender,
  );
  final selectedTraumas = await catalogRepo.getTraumasByIds(traumaIds);
  final selectedActivities =
      await catalogRepo.getActivitiesByIds(activityIds);

  final diseaseParams = <String, double>{
    for (final id in diseaseIds)
      if (allDiseaseParams[id] != null) id: allDiseaseParams[id]!,
  };
  final traumaParams = <int, double>{
    for (final id in traumaIds)
      if (allTraumaParams[id] != null) id: allTraumaParams[id]!,
  };
  final activityParams = <int, double>{
    for (final id in activityIds)
      if (allActivityParams[id] != null) id: allActivityParams[id]!,
  };
  final reviveBonus = await hpRepo.getReviveBonus();

  final state = HealthState(
    user: user,
    selectedDiseases: selectedDiseases,
    selectedTraumas: selectedTraumas,
    selectedActivities: selectedActivities,
    diseaseParams: diseaseParams,
    traumaParams: traumaParams,
    activityParams: activityParams,
    reviveBonus: reviveBonus,
  );

  return HealthState.recalculate(state);
});
