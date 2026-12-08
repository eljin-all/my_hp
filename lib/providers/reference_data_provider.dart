import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/disease.dart';
import '../services/disease_service.dart';

final allDiseasesProvider =
    FutureProvider.family<List<Disease>, String>((ref, gender) {
  return DiseaseService.loadDiseases(gender: gender);
});

final allTraumasProvider = FutureProvider<List<Map<String, dynamic>>>((ref) {
  return DiseaseService.loadTraumas();
});

final allActivitiesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) {
  return DiseaseService.loadActivities();
});
