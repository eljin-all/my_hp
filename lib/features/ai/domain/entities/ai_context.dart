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

class AiContext {
  final String gender;
  final AiUserContext? user;
  final int currentHp;
  final int maxHp;
  final List<String> selectedEntries;
  final List<DiaryEntry> recentDiary;
  final CatalogCandidates candidates;
  final String userText;

  const AiContext({
    required this.gender,
    required this.user,
    required this.currentHp,
    required this.maxHp,
    required this.selectedEntries,
    required this.recentDiary,
    required this.candidates,
    required this.userText,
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
