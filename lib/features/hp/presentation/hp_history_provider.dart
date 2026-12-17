import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';

final hpHistoryProvider =
    AsyncNotifierProvider<HpHistory, List<HpRecord>>(HpHistory.new);

class HpHistory extends AsyncNotifier<List<HpRecord>> {
  @override
  Future<List<HpRecord>> build() =>
      ref.read(hpRepositoryProvider).getHistory();

  Future<void> addRecord(int hp) async {
    final repo = ref.read(hpRepositoryProvider);
    await repo.addRecord(hp);
    state = AsyncValue.data(await repo.getHistory());
  }

  Future<void> refresh() async {
    state = AsyncValue.data(await ref.read(hpRepositoryProvider).getHistory());
  }
}
