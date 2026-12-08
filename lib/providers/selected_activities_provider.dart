import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/user_service.dart';

final selectedActivitiesProvider =
    AsyncNotifierProvider<SelectedActivities, List<int>>(
  SelectedActivities.new,
);

class SelectedActivities extends AsyncNotifier<List<int>> {
  @override
  Future<List<int>> build() => UserService.getActivities();

  Future<void> toggle(int id, {double? param}) async {
    final current = await future;
    if (current.contains(id)) {
      await deselect(id);
    } else {
      await select(id, param: param ?? 1);
    }
  }

  Future<void> select(int id, {double param = 1}) async {
    final current = List<int>.from(await future);
    if (!current.contains(id)) current.add(id);
    await UserService.saveActivityParam(id, param);
    await UserService.saveActivities(current);
    state = AsyncValue.data(current);
  }

  Future<void> updateParam(int id, double param) async {
    final current = await future;
    if (!current.contains(id)) return;
    await UserService.saveActivityParam(id, param);
    state = AsyncValue.data(List<int>.from(current));
  }

  Future<void> deselect(int id) async {
    final current = List<int>.from(await future)..remove(id);
    await UserService.removeActivityParam(id);
    await UserService.saveActivities(current);
    state = AsyncValue.data(current);
  }
}
