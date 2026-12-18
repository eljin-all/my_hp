import 'package:project_hp/features/ai/domain/entities/ai_context.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_gateway.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';

/// Собирает компактный контекст для одного запроса к AI:
/// профиль, HP, выбранные записи, последние записи дневника и
/// релевантные кандидаты из каталога (SQLite-поиск).
class AiContextBuilder {
  AiContextBuilder(this._catalog);

  final CatalogGateway _catalog;

  Future<AiContext> build({
    required String text,
    required HealthState health,
    required List<DiaryEntry> diary,
    List<MedicationCourse> medicationCourses = const [],
    DateTime? now,
  }) async {
    final user = health.user;
    final gender = user?.gender ?? 'male';
    final candidates = await _catalog.retrieve(text: text, gender: gender);
    final moment = now ?? DateTime.now();
    final activeMedications = medicationCourses
        .where((course) => course.id != null && course.isActiveOn(moment))
        .map(
          (course) => AiMedicationCourse(
            id: course.id!,
            name: course.name,
            dosage: course.dosage,
            times: course.sortedTimes,
          ),
        )
        .toList();

    final selected = <String>[
      ...health.selectedDiseases.map((d) => 'болезнь: ${d.name}'),
      ...health.selectedTraumas.map((t) => 'симптом: ${t.name}'),
      ...health.selectedActivities.map((a) => 'активность: ${a.name}'),
    ];

    return AiContext(
      gender: gender,
      user: user == null
          ? null
          : AiUserContext(
              genderLabel: user.gender == 'female' ? 'женщина' : 'мужчина',
              age: user.age,
              height: user.height,
              weight: user.weight,
              bmi: user.bmi,
            ),
      currentHp: health.currentHp,
      maxHp: health.maxHp,
      selectedEntries: selected,
      recentDiary: diary.take(3).toList(),
      candidates: candidates,
      userText: text,
      medicationCourses: activeMedications,
    );
  }
}
