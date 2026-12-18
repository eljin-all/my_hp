import 'package:project_hp/features/catalog/data/catalog_repository.dart';
import 'package:project_hp/features/catalog/domain/entities/catalog_candidates.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_gateway.dart';

/// Доступ к каталогу (SQLite), без загрузки всей базы в память.
class CatalogRetriever implements CatalogGateway {
  CatalogRetriever(this._repository);

  final CatalogRepository _repository;

  @override
  Future<CatalogCandidates> retrieve({
    required String text,
    required String gender,
    int diseaseLimit = 28,
  }) {
    return _repository.findCandidates(
      text: text,
      gender: gender,
      diseaseLimit: diseaseLimit,
    );
  }

  @override
  Future<Disease?> resolveDisease({
    required String code,
    required String name,
    required String gender,
  }) {
    return _repository.resolveDisease(code: code, name: name, gender: gender);
  }
}
