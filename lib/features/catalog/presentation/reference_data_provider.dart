import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma.dart';

final allTraumasProvider = FutureProvider<List<Trauma>>((ref) {
  return ref.watch(catalogRepositoryProvider).getTraumas();
});

final allActivitiesProvider = FutureProvider<List<Activity>>((ref) {
  return ref.watch(catalogRepositoryProvider).getActivities();
});
