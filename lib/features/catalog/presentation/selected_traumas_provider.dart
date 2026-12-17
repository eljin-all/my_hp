import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma_details.dart';

final selectedTraumasProvider =
    AsyncNotifierProvider<SelectedTraumas, List<int>>(SelectedTraumas.new);

/// Детали выбранных симптомов: интенсивность, дата начала, длительность.
final selectedTraumaDetailsProvider =
    FutureProvider.autoDispose<Map<int, TraumaDetails>>((ref) {
  ref.watch(selectedTraumasProvider);
  return ref.read(selectionRepositoryProvider).getTraumaDetails();
});

class SelectedTraumas extends AsyncNotifier<List<int>> {
  @override
  Future<List<int>> build() =>
      ref.read(selectionRepositoryProvider).getTraumas();

  Future<void> _reload() async {
    final latest = await ref.read(selectionRepositoryProvider).getTraumas();
    state = AsyncValue.data(latest);
  }

  Future<void> toggle(int id, {double? param}) async {
    final current = await future;
    if (current.contains(id)) {
      await deselect(id);
    } else {
      await select(id, param: param ?? 1);
    }
  }

  Future<void> select(int id, {double param = 1}) async {
    await ref.read(selectionRepositoryProvider).saveTraumaParam(id, param);
    await _reload();
  }

  Future<void> updateParam(int id, double param) async {
    final current = await future;
    if (!current.contains(id)) return;
    await ref.read(selectionRepositoryProvider).saveTraumaParam(id, param);
    await _reload();
  }

  Future<void> updateTracking(
    int id, {
    required double param,
    DateTime? startedAt,
    int? durationDays,
  }) async {
    await ref.read(selectionRepositoryProvider).saveTraumaTracking(
          id,
          param: param,
          startedAt: startedAt,
          durationDays: durationDays,
        );
    await _reload();
  }

  Future<void> deselect(int id) async {
    await ref.read(selectionRepositoryProvider).removeTraumaParam(id);
    await _reload();
  }
}
