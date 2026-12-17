import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/reports/data/report_service.dart';

final reportServiceProvider = Provider<ReportService>((ref) {
  return ReportService(
    profileRepository: ref.watch(profileRepositoryProvider),
    selectionRepository: ref.watch(selectionRepositoryProvider),
    catalogRepository: ref.watch(catalogRepositoryProvider),
    diaryRepository: ref.watch(diaryRepositoryProvider),
    hpRepository: ref.watch(hpRepositoryProvider),
  );
});
