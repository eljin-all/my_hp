import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';

/// Запрос к таблице болезней в SQLite.
class DiseaseQuery {
  final String gender;
  final String? system;
  final String? search;
  final List<String>? ids;

  const DiseaseQuery({
    required this.gender,
    this.system,
    this.search,
    this.ids,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DiseaseQuery &&
        other.gender == gender &&
        other.system == system &&
        other.search == search &&
        _listEquals(other.ids, ids);
  }

  @override
  int get hashCode => Object.hash(
        gender,
        system,
        search,
        ids == null ? null : Object.hashAll(ids!),
      );

  static bool _listEquals(List<String>? a, List<String>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

final diseaseQueryProvider =
    FutureProvider.autoDispose.family<List<Disease>, DiseaseQuery>(
  (ref, query) async {
    final repo = ref.watch(catalogRepositoryProvider);
    final ids = query.ids;
    if (ids != null) {
      return repo.getDiseasesByIds(ids, gender: query.gender);
    }
    return repo.getDiseases(
      gender: query.gender,
      system: query.system,
      query: query.search,
    );
  },
);
