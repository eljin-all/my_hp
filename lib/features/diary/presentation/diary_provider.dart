import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';

final diaryProvider =
    AsyncNotifierProvider<DiaryNotifier, List<DiaryEntry>>(DiaryNotifier.new);

class DiaryNotifier extends AsyncNotifier<List<DiaryEntry>> {
  @override
  Future<List<DiaryEntry>> build() =>
      ref.read(diaryRepositoryProvider).load();

  Future<void> addEntry({
    required int mood,
    required int energy,
    required double sleepHours,
    required String note,
    DateTime? date,
  }) async {
    final entry = DiaryEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      date: date ?? DateTime.now(),
      mood: mood,
      energy: energy,
      sleepHours: sleepHours,
      note: note.trim(),
    );
    final repo = ref.read(diaryRepositoryProvider);
    await repo.add(entry);
    state = AsyncValue.data(await repo.load());
  }

  Future<void> deleteEntry(String id) async {
    final repo = ref.read(diaryRepositoryProvider);
    await repo.delete(id);
    state = AsyncValue.data(await repo.load());
  }

  Future<void> clear() async {
    await ref.read(diaryRepositoryProvider).clear();
    state = const AsyncValue.data([]);
  }
}
