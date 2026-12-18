import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/utils/time_format.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/ai/presentation/ai_chat_controller.dart';
import 'package:project_hp/features/catalog/presentation/diseases_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_activities_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_traumas_provider.dart';
import 'package:project_hp/features/medications/presentation/medications_provider.dart';

/// Применение предложений AI к записям пользователя.
class AiApplyActions {
  const AiApplyActions._();

  static Future<String?> applySuggestion(
    WidgetRef ref,
    AiSuggestion suggestion,
  ) async {
    switch (suggestion.type) {
      case AiSuggestionType.activity:
        final id = int.tryParse(suggestion.id);
        if (id == null) return null;
        await ref
            .read(selectedActivitiesProvider.notifier)
            .select(id, param: suggestion.param);
        break;
      case AiSuggestionType.trauma:
        final id = int.tryParse(suggestion.id);
        if (id == null) return null;
        await ref
            .read(selectedTraumasProvider.notifier)
            .select(id, param: suggestion.param);
        break;
      case AiSuggestionType.disease:
        if (suggestion.id.isEmpty) return null;
        await ref
            .read(selectedDiseasesProvider.notifier)
            .select(suggestion.id, param: suggestion.param);
        break;
    }
    ref.read(aiChatControllerProvider.notifier).markApplied(suggestion.id);
    return suggestion.isPossible
        ? '«${suggestion.name}» добавлено как возможная болезнь — проверь у врача'
        : '«${suggestion.name}» добавлено';
  }

  static Future<void> applyAll(
    WidgetRef ref,
    List<AiSuggestion> suggestions,
    Set<String> applied,
  ) async {
    final pending = suggestions.where((s) => !applied.contains(s.id)).toList();
    for (final suggestion in pending) {
      await applySuggestion(ref, suggestion);
    }
  }

  static Future<String?> applyMedicationMark(
    WidgetRef ref,
    AiMedicationMark mark,
  ) async {
    final meds = ref.read(medicationsProvider).valueOrNull;
    final course = meds?.courseById(mark.courseId);
    if (meds == null || course == null) {
      return 'Курс лекарства не найден';
    }
    final now = ref.read(clockProvider).now();
    final minutes = mark.minutes ?? _nearestMinutes(course.sortedTimes, now);
    if (minutes == null) return null;
    await ref
        .read(medicationsProvider.notifier)
        .toggleIntake(
          medicationId: mark.courseId,
          date: now,
          minutes: minutes,
          taken: true,
        );
    ref.read(aiChatControllerProvider.notifier).markApplied(mark.key);
    return 'Приём «${course.name}» отмечен в ${formatMinutesOfDay(minutes)}';
  }

  static int? _nearestMinutes(List<int> times, DateTime now) {
    if (times.isEmpty) return null;
    final nowMinutes = now.hour * 60 + now.minute;
    var best = times.first;
    var bestDiff = (best - nowMinutes).abs();
    for (final minutes in times.skip(1)) {
      final diff = (minutes - nowMinutes).abs();
      if (diff < bestDiff) {
        best = minutes;
        bestDiff = diff;
      }
    }
    return best;
  }
}
