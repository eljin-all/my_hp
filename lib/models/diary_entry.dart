import 'package:flutter/material.dart';

class DiaryEntry {
  final String id;
  final DateTime date;
  final int mood; // 1..5
  final int energy; // 1..5
  final double sleepHours;
  final String note;

  const DiaryEntry({
    required this.id,
    required this.date,
    required this.mood,
    required this.energy,
    required this.sleepHours,
    required this.note,
  });

  String get moodEmoji {
    switch (mood) {
      case 1:
        return '😞';
      case 2:
        return '😕';
      case 3:
        return '😐';
      case 4:
        return '🙂';
      default:
        return '🤩';
    }
  }

  String get moodLabel {
    switch (mood) {
      case 1:
        return 'Плохо';
      case 2:
        return 'Так себе';
      case 3:
        return 'Нормально';
      case 4:
        return 'Хорошо';
      default:
        return 'Отлично';
    }
  }

  Color get moodColor {
    switch (mood) {
      case 1:
        return const Color(0xFFFF6B6B);
      case 2:
        return const Color(0xFFFFA94D);
      case 3:
        return const Color(0xFFFFD43B);
      case 4:
        return const Color(0xFF69DB7C);
      default:
        return const Color(0xFF38D9A9);
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'mood': mood,
        'energy': energy,
        'sleepHours': sleepHours,
        'note': note,
      };

  factory DiaryEntry.fromJson(Map<String, dynamic> json) {
    return DiaryEntry(
      id: json['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      mood: ((json['mood'] as num?)?.toInt() ?? 3).clamp(1, 5).toInt(),
      energy: ((json['energy'] as num?)?.toInt() ?? 3).clamp(1, 5).toInt(),
      sleepHours: (json['sleepHours'] as num?)?.toDouble() ?? 8,
      note: json['note'] as String? ?? '',
    );
  }
}
