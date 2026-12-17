import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma.dart';
import 'package:project_hp/features/hp/domain/services/hp_service.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';

class HealthState {
  final UserModel? user;
  final List<Disease> selectedDiseases;
  final List<Trauma> selectedTraumas;
  final List<Activity> selectedActivities;
  final Map<String, double> diseaseParams;
  final Map<int, double> traumaParams;
  final Map<int, double> activityParams;
  final int maxHp;
  final int currentHp;
  final int imtDebuff;
  final int reviveBonus;

  const HealthState({
    this.user,
    this.selectedDiseases = const [],
    this.selectedTraumas = const [],
    this.selectedActivities = const [],
    this.diseaseParams = const {},
    this.traumaParams = const {},
    this.activityParams = const {},
    this.maxHp = 100,
    this.currentHp = 100,
    this.imtDebuff = 0,
    this.reviveBonus = 0,
  });

  List<String> get selectedDiseaseIds =>
      selectedDiseases.map((d) => d.id).toList();

  List<int> get selectedTraumaIds =>
      selectedTraumas.map((t) => t.id).toList();

  List<int> get selectedActivityIds =>
      selectedActivities.map((a) => a.id).toList();

  HealthState copyWith({
    UserModel? user,
    List<Disease>? selectedDiseases,
    List<Trauma>? selectedTraumas,
    List<Activity>? selectedActivities,
    Map<String, double>? diseaseParams,
    Map<int, double>? traumaParams,
    Map<int, double>? activityParams,
    int? maxHp,
    int? currentHp,
    int? imtDebuff,
    int? reviveBonus,
  }) {
    return HealthState(
      user: user ?? this.user,
      selectedDiseases: selectedDiseases ?? this.selectedDiseases,
      selectedTraumas: selectedTraumas ?? this.selectedTraumas,
      selectedActivities: selectedActivities ?? this.selectedActivities,
      diseaseParams: diseaseParams ?? this.diseaseParams,
      traumaParams: traumaParams ?? this.traumaParams,
      activityParams: activityParams ?? this.activityParams,
      maxHp: maxHp ?? this.maxHp,
      currentHp: currentHp ?? this.currentHp,
      imtDebuff: imtDebuff ?? this.imtDebuff,
      reviveBonus: reviveBonus ?? this.reviveBonus,
    );
  }

  double systemPercent(String systemId) {
    return HpService.systemPercent(
      maxHp: maxHp,
      systemId: systemId,
      selectedDiseases: selectedDiseases,
      diseaseParams: diseaseParams,
      selectedTraumas: selectedTraumas,
      traumaParams: traumaParams,
    );
  }

  static HealthState recalculate(HealthState prev) {
    if (prev.user == null) {
      return prev.copyWith(
        currentHp: 100,
        maxHp: 100,
        imtDebuff: 0,
      );
    }

    final user = prev.user!;
    final maxHp = HpService.calculateMaxHp(user);
    final imtDebuff = HpService.getImtDebuff(user);

    final currentHp = HpService.applyEffects(
      maxHp,
      user,
      prev.selectedDiseases,
      prev.diseaseParams,
      prev.selectedTraumas,
      prev.traumaParams,
      prev.selectedActivities,
      prev.activityParams,
      reviveBonus: prev.reviveBonus,
    );

    return prev.copyWith(
      maxHp: maxHp,
      imtDebuff: imtDebuff,
      currentHp: currentHp,
    );
  }
}
