import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma.dart';

class CatalogCandidates {
  final List<Disease> diseases;
  final List<Trauma> traumas;
  final List<Activity> activities;

  const CatalogCandidates({
    required this.diseases,
    required this.traumas,
    required this.activities,
  });

  static const empty = CatalogCandidates(
    diseases: [],
    traumas: [],
    activities: [],
  );
}

enum CatalogLocalSuggestionType { activity, trauma, disease }

/// Локальное совпадение по каталогу без зависимости от AI-слоя.
class CatalogLocalSuggestion {
  final CatalogLocalSuggestionType type;
  final String id;
  final String name;
  final double param;
  final double confidence;
  final String reason;
  final int? hpEffect;

  const CatalogLocalSuggestion({
    required this.type,
    required this.id,
    required this.name,
    required this.param,
    required this.confidence,
    required this.reason,
    this.hpEffect,
  });
}
