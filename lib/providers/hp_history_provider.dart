import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/user_service.dart';

final hpHistoryProvider =
    AsyncNotifierProvider<HpHistory, List<Map<String, dynamic>>>(
  HpHistory.new,
);

class HpHistory extends AsyncNotifier<List<Map<String, dynamic>>> {
  @override
  Future<List<Map<String, dynamic>>> build() => UserService.getHpHistory();

  Future<void> addRecord(int hp) async {
    await UserService.addHpRecord(hp);
    state = AsyncValue.data(await UserService.getHpHistory());
  }

  Future<void> refresh() async {
    state = AsyncValue.data(await UserService.getHpHistory());
  }
}
