import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/diary_entry.dart';
import '../services/diary_service.dart';

final diaryProvider =
    AsyncNotifierProvider<DiaryNotifier, List<DiaryEntry>>(DiaryNotifier.new);

class DiaryNotifier extends AsyncNotifier<List<DiaryEntry>> {
  @override
  Future<List<DiaryEntry>> build() => DiaryService.load();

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
    await DiaryService.add(entry);
    state = AsyncValue.data(await DiaryService.load());
  }

  Future<void> deleteEntry(String id) async {
    await DiaryService.delete(id);
    state = AsyncValue.data(await DiaryService.load());
  }

  Future<void> clear() async {
    await DiaryService.clear();
    state = const AsyncValue.data([]);
  }
}
