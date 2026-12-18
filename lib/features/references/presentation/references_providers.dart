import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/references/domain/entities/reference_entities.dart';

final foodsQueryProvider = FutureProvider.autoDispose
    .family<List<FoodItem>, String>((ref, query) {
      return ref.watch(catalogRepositoryProvider).getFoods(query: query);
    });

final referenceEntriesQueryProvider = FutureProvider.autoDispose
    .family<List<ReferenceEntry>, ({ReferenceSection section, String query})>((
      ref,
      key,
    ) {
      return ref
          .watch(catalogRepositoryProvider)
          .getReferenceEntries(key.section, query: key.query);
    });
