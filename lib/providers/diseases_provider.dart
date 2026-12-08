import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/user_service.dart';

final selectedDiseasesProvider =
    AsyncNotifierProvider<SelectedDiseases, List<String>>(SelectedDiseases.new);

class SelectedDiseases extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() => UserService.getDiseases();

  Future<void> toggle(String id, {double? param}) async {
    final current = await future;
    if (current.contains(id)) {
      await deselect(id);
    } else {
      await select(id, param: param ?? 1);
    }
  }

  Future<void> select(String id, {double param = 1}) async {
    final current = List<String>.from(await future);
    if (!current.contains(id)) current.add(id);
    await UserService.saveDiseaseParam(id, param);
    await UserService.saveDiseases(current);
    state = AsyncValue.data(current);
  }

  Future<void> updateParam(String id, double param) async {
    final current = List<String>.from(await future);
    if (!current.contains(id)) return;
    await UserService.saveDiseaseParam(id, param);
    state = AsyncValue.data(List<String>.from(current));
  }

  Future<void> deselect(String id) async {
    final current = List<String>.from(await future)..remove(id);
    await UserService.removeDiseaseParam(id);
    await UserService.saveDiseases(current);
    state = AsyncValue.data(current);
  }
}
