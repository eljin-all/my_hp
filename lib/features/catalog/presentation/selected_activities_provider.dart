import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';

final selectedActivitiesProvider =
    AsyncNotifierProvider<SelectedActivities, List<int>>(
  SelectedActivities.new,
);

class SelectedActivities extends AsyncNotifier<List<int>> {
  @override
  Future<List<int>> build() =>
      ref.read(selectionRepositoryProvider).getActivities();

  Future<void> _reload() async {
    final latest = await ref.read(selectionRepositoryProvider).getActivities();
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
    await ref.read(selectionRepositoryProvider).saveActivityParam(id, param);
    await _reload();
  }

  Future<void> updateParam(int id, double param) async {
    final current = await future;
    if (!current.contains(id)) return;
    await ref.read(selectionRepositoryProvider).saveActivityParam(id, param);
    await _reload();
  }

  Future<void> deselect(int id) async {
    await ref.read(selectionRepositoryProvider).removeActivityParam(id);
    await _reload();
  }
}
