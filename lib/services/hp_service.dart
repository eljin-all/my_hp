import '../models/disease.dart';
import '../models/user_model.dart';
import '../state/model_state.dart';

class EffectScale {
  final int min;
  final int max;
  final String label;
  final double divisor;
  final bool fixed;

  const EffectScale({
    required this.min,
    required this.max,
    required this.label,
    required this.divisor,
    this.fixed = false,
  });

  int get divisions => (max - min).clamp(1, 100);
}

class HpService {
  static int _baseHpByAge(int age) {
    if (age <= 12) return 70;
    if (age <= 17) return 90;
    if (age <= 60) return 100;
    if (age <= 75) return 90;
    return 70;
  }

  static double bmi(UserModel user) {
    if (user.heightM <= 0) return 0;
    return user.weight / (user.heightM * user.heightM);
  }

  static int calculateMaxHp(UserModel user) {
    var baseHp = _baseHpByAge(user.age);
    final value = bmi(user);
    if (value < 18.5 || value > 24.9) {
      baseHp = (baseHp * 0.9).round();
    }
    return baseHp;
  }

  static int getImtDebuff(UserModel user) {
    final baseHp = _baseHpByAge(user.age);
    final value = bmi(user);
    if (value < 18.5 || value > 24.9) {
      return baseHp - (baseHp * 0.9).round();
    }
    return 0;
  }

  static int getAgeDebuff(UserModel user) => 100 - _baseHpByAge(user.age);

  static EffectScale diseaseScale(Disease disease) {
    if (disease.system == 'oncology') {
      return const EffectScale(
        min: 1,
        max: 5,
        label: 'Стадия',
        divisor: 5,
      );
    }
    if (disease.system == 'oral_cavity') {
      return const EffectScale(
        min: 1,
        max: 32,
        label: 'Количество зубов',
        divisor: 32,
      );
    }
    if (disease.system == 'skin' || disease.system == 'nervous_system') {
      return const EffectScale(
        min: 1,
        max: 3,
        label: 'Степень',
        divisor: 3,
      );
    }
    return const EffectScale(
      min: 1,
      max: 5,
      label: 'Сила',
      divisor: 5,
    );
  }

  static EffectScale traumaScale(Map<String, dynamic> trauma) {
    if (trauma['system'] == 'oral_cavity') {
      return const EffectScale(
        min: 1,
        max: 32,
        label: 'Количество зубов',
        divisor: 32,
      );
    }
    if ((trauma['scale_type'] as int? ?? 0) == 0) {
      return const EffectScale(
        min: 1,
        max: 1,
        label: 'Без шкалы',
        divisor: 1,
        fixed: true,
      );
    }
    return const EffectScale(
      min: 1,
      max: 10,
      label: 'Интенсивность',
      divisor: 10,
    );
  }

  static EffectScale activityScale(Map<String, dynamic> activity) {
    return const EffectScale(
      min: 1,
      max: 7,
      label: 'Раз в неделю',
      divisor: 7,
    );
  }

  static double calculateDiseaseEffect(Disease disease, double param) {
    final scale = diseaseScale(disease);
    final value = param.clamp(scale.min, scale.max).toDouble();
    return disease.hp * (value / scale.divisor);
  }

  static double calculateTraumaEffect(
    Map<String, dynamic> trauma,
    double param,
  ) {
    final minusHp = (trauma['minus_hp'] as num?)?.toDouble() ?? 0;
    final scale = traumaScale(trauma);
    if (scale.fixed) return minusHp;
    final value = param.clamp(scale.min, scale.max).toDouble();
    return minusHp * (value / scale.divisor);
  }

  static double calculateActivityEffect(
    Map<String, dynamic> activity,
    double param,
  ) {
    final plusHp =
        ((activity['plus_hp'] ?? activity['hp']) as num?)?.toDouble() ?? 0;
    final scale = activityScale(activity);
    final value = param.clamp(scale.min, scale.max).toDouble();
    return plusHp * (value / scale.divisor);
  }

  static int applyEffects(
    int maxHp,
    UserModel user,
    List<Disease> diseases,
    Map<String, double> diseaseParams,
    List<Map<String, dynamic>> traumas,
    Map<int, double> traumaParams,
    List<Map<String, dynamic>> activities,
    Map<int, double> activityParams, {
    int reviveBonus = 0,
  }) {
    var hp = maxHp.toDouble();
    for (final disease in diseases) {
      final param = diseaseParams[disease.id] ?? 1;
      hp -= calculateDiseaseEffect(disease, param);
    }
    for (final trauma in traumas) {
      final id = trauma['id'] as int;
      final param = traumaParams[id] ?? 1;
      hp -= calculateTraumaEffect(trauma, param);
    }
    for (final activity in activities) {
      final id = activity['id'] as int;
      final param = activityParams[id] ?? 1;
      hp += calculateActivityEffect(activity, param);
    }

    var result = hp.round().clamp(1, maxHp);
    if (reviveBonus > 0) {
      result = result.clamp(reviveBonus, maxHp);
    }
    return result;
  }

  static double systemPercent({
    required int maxHp,
    required String systemId,
    required List<Disease> allDiseases,
    required List<String> selectedDiseaseIds,
    required Map<String, double> diseaseParams,
    required List<Map<String, dynamic>> allTraumas,
    required List<int> selectedTraumaIds,
    required Map<int, double> traumaParams,
  }) {
    if (maxHp <= 0) return 0;
    var hp = maxHp.toDouble();

    for (final disease in allDiseases) {
      if (disease.system != systemId) continue;
      if (!selectedDiseaseIds.contains(disease.id)) continue;
      hp -= calculateDiseaseEffect(disease, diseaseParams[disease.id] ?? 1);
    }

    for (final trauma in allTraumas) {
      if (trauma['system'] != systemId) continue;
      final id = trauma['id'] as int;
      if (!selectedTraumaIds.contains(id)) continue;
      hp -= calculateTraumaEffect(trauma, traumaParams[id] ?? 1);
    }

    return (hp / maxHp).clamp(0.0, 1.0);
  }

  static ModelState modelStateForPercent(double percent) {
    if (percent > 0.7) return ModelState.good;
    if (percent > 0.4) return ModelState.mid;
    return ModelState.bad;
  }

  static String statusLabel(int currentHp, int maxHp) {
    final percent = maxHp <= 0 ? 0.0 : currentHp / maxHp;
    if (percent > 0.7) return 'В хорошей форме';
    if (percent > 0.4) return 'Есть над чем поработать';
    return 'Нужно восстановление';
  }
}
