import 'package:project_hp/features/catalog/domain/entities/catalog_candidates.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';

/// Общий контракт доступа к каталогу для AI-слоя и распознавания диагнозов.
abstract class CatalogGateway {
  Future<CatalogCandidates> retrieve({
    required String text,
    required String gender,
    int diseaseLimit = 28,
  });

  Future<Disease?> resolveDisease({
    required String code,
    required String name,
    required String gender,
  });
}
