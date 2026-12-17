import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';

final selectedDiseasesProvider =
    AsyncNotifierProvider<SelectedDiseases, List<String>>(SelectedDiseases.new);

class SelectedDiseases extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() =>
      ref.read(selectionRepositoryProvider).getDiseases();

  Future<void> _reload() async {
    final latest = await ref.read(selectionRepositoryProvider).getDiseases();
    state = AsyncValue.data(latest);
  }

  Future<void> toggle(String id, {double? param}) async {
    final current = await future;
    if (current.contains(id)) {
      await deselect(id);
    } else {
      await select(id, param: param ?? 1);
    }
  }

  Future<void> select(String id, {double param = 1}) async {
    await ref.read(selectionRepositoryProvider).saveDiseaseParam(id, param);
    await _reload();
  }

  Future<void> updateParam(String id, double param) async {
    final current = await future;
    if (!current.contains(id)) return;
    await ref.read(selectionRepositoryProvider).saveDiseaseParam(id, param);
    await _reload();
  }

  Future<void> deselect(String id) async {
    await ref.read(selectionRepositoryProvider).removeDiseaseParam(id);
    await _reload();
  }
}
