import 'package:flutter/services.dart';

import '../models/disease.dart';

class DiseaseService {
  static Future<List<Disease>> loadDiseases({String gender = 'male'}) async {
    final raw = await rootBundle.loadString('assets/databases/diseases.csv');
    final lines = raw.split('\n');

    // В CSV нет заголовка: первая строка — уже болезнь (A00).
    final diseases = lines
        .where((line) => line.trim().isNotEmpty)
        .map((line) {
          try {
            return Disease.fromCsv(line);
          } catch (_) {
            return null;
          }
        })
        .whereType<Disease>()
        .where((d) => d.id != 'invalid')
        .toList();

    return diseases.where((d) {
      if (d.id.endsWith('_f')) return gender == 'female';
      if (d.id.endsWith('_m')) return gender == 'male';
      return true;
    }).toList();
  }

  static Future<List<Map<String, dynamic>>> loadTraumas() async {
    final raw = await rootBundle.loadString('assets/databases/traumas.csv');
    final lines = raw.split('\n');
    final result = <Map<String, dynamic>>[];

    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      final row = line.split(';');
      if (row.length < 4) continue;
      final id = int.tryParse(row[0].trim());
      final minusHp = int.tryParse(row[2].trim());
      final scale = int.tryParse(row[3].trim());
      if (id == null || minusHp == null || scale == null) continue;
      result.add({
        'id': id,
        'name': row[1].trim(),
        'minus_hp': minusHp,
        'scale_type': scale,
        'system': row.length > 4 ? row[4].trim().toLowerCase() : '',
      });
    }
    return result;
  }

  static Future<List<Map<String, dynamic>>> loadActivities() async {
    final raw = await rootBundle.loadString('assets/databases/activities.csv');
    final lines = raw.split('\n');
    final result = <Map<String, dynamic>>[];

    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      final row = line.split(';');
      if (row.length < 3) continue;
      final id = int.tryParse(row[0].trim());
      final hp = int.tryParse(row[2].trim());
      if (id == null || hp == null) continue;
      result.add({
        'id': id,
        'name': row[1].trim(),
        'hp': hp,
      });
    }
    return result;
  }
}
