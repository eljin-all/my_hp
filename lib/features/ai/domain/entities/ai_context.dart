import 'package:project_hp/features/catalog/domain/services/catalog_matcher.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';

class AiUserContext {
  final String genderLabel;
  final int age;
  final double height;
  final double weight;
  final double bmi;

  const AiUserContext({
    required this.genderLabel,
    required this.age,
    required this.height,
    required this.weight,
    required this.bmi,
  });

  String get summary =>
      '$genderLabel, $age лет, рост ${height.toStringAsFixed(0)} см, '
      'вес ${weight.toStringAsFixed(1)} кг, ИМТ ${bmi.toStringAsFixed(1)}';
}

class AiMedicationCourse {
  final int id;
  final String name;
  final String dosage;
  final List<int> times;

  const AiMedicationCourse({
    required this.id,
    required this.name,
    required this.dosage,
    required this.times,
  });

  static String timeLabel(int minutes) {
    final hour = (minutes ~/ 60).clamp(0, 23).toString().padLeft(2, '0');
    final minute = (minutes % 60).clamp(0, 59).toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  List<String> get timeLabels =>
      times.map(timeLabel).toList(growable: false);
}

class AiContext {
  final String gender;
  final AiUserContext? user;
  final int currentHp;
  final int maxHp;
  final List<String> selectedEntries;
  final List<DiaryEntry> recentDiary;
  final CatalogCandidates candidates;
  final String userText;
  final List<AiMedicationCourse> medicationCourses;

  const AiContext({
    required this.gender,
    required this.user,
    required this.currentHp,
    required this.maxHp,
    required this.selectedEntries,
    required this.recentDiary,
    required this.candidates,
    required this.userText,
    this.medicationCourses = const [],
  });

  String get selectedSummary =>
      selectedEntries.isEmpty ? 'пока ничего' : selectedEntries.join('; ');

  String get recentDiarySummary {
    if (recentDiary.isEmpty) return 'нет';
    return recentDiary.map((entry) {
      return '${entry.date.day}.${entry.date.month}: '
          'настроение ${entry.mood}/5, энергия ${entry.energy}/5, '
          'сон ${entry.sleepHours.toStringAsFixed(1)} ч, '
          'заметка: "${entry.note}"';
    }).join(' | ');
  }
}
