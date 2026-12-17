import 'package:flutter_test/flutter_test.dart';
import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';
import 'package:project_hp/features/hp/domain/services/hp_service.dart';
import 'package:project_hp/features/systems/domain/model_state.dart';

void main() {
  const user = UserModel(
    name: 'Тест',
    age: 30,
    height: 175,
    weight: 70,
    gender: 'male',
  );

  test('нормальный ИМТ даёт максимальный HP 100', () {
    expect(HpService.calculateMaxHp(user), 100);
    expect(HpService.getImtDebuff(user), 0);
    expect(HpService.getAgeDebuff(user), 0);
  });

  test('отклонение ИМТ снижает максимальный HP на 10%', () {
    const heavy = UserModel(
      age: 30,
      height: 175,
      weight: 100,
      gender: 'male',
    );
    expect(HpService.calculateMaxHp(heavy), 90);
    expect(HpService.getImtDebuff(heavy), 10);
  });

  test('болезнь вычитает HP пропорционально параметру', () {
    final disease = Disease(
      id: 'test',
      name: 'Тестовая болезнь',
      hp: 50,
      system: 'cardiovascular_system',
    );
    expect(HpService.calculateDiseaseEffect(disease, 1), 10);
    expect(HpService.calculateDiseaseEffect(disease, 5), 50);
  });

  test('активность добавляет HP и не превышает максимум', () {
    const activity = Activity(id: 1, name: 'Прогулка', hp: 7);
    expect(HpService.calculateActivityEffect(activity, 7), 7);
    final result = HpService.applyEffects(
      100,
      user,
      const [],
      const {},
      const [],
      const {},
      [activity],
      {1: 7},
    );
    expect(result, 100);
  });

  test('HP не опускается ниже единицы', () {
    final disease = Disease(
      id: 'deadly',
      name: 'Очень тяжёлая болезнь',
      hp: 200,
      system: 'oncology',
    );
    final result = HpService.applyEffects(
      100,
      user,
      [disease],
      {'deadly': 5},
      const [],
      const {},
      const [],
      const {},
    );
    expect(result, 1);
  });

  test('бонус восстановления поднимает HP после нуля', () {
    final disease = Disease(
      id: 'deadly',
      name: 'Очень тяжёлая болезнь',
      hp: 200,
      system: 'oncology',
    );
    final result = HpService.applyEffects(
      100,
      user,
      [disease],
      {'deadly': 5},
      const [],
      const {},
      const [],
      const {},
      reviveBonus: 10,
    );
    expect(result, 10);
  });

  test('параметры болезней, травм и активностей клампятся по шкале', () {
    const disease = Disease(
      id: 'skin1',
      name: 'Кожная болезнь',
      hp: 30,
      system: 'skin',
    );
    expect(HpService.calculateDiseaseEffect(disease, 0), 10);
    expect(HpService.calculateDiseaseEffect(disease, 99), 30);

    const trauma = Trauma(
      id: 1,
      name: 'Фиксированная травма',
      minusHp: 7,
      scaleType: 0,
      system: 'common',
    );
    expect(HpService.calculateTraumaEffect(trauma, 1), 7);
    expect(HpService.calculateTraumaEffect(trauma, 10), 7);
    const scaledTrauma = Trauma(
      id: 2,
      name: 'Шкала 10',
      minusHp: 20,
      scaleType: 1,
      system: 'common',
    );
    expect(HpService.calculateTraumaEffect(scaledTrauma, 0), 2);
    expect(HpService.calculateTraumaEffect(scaledTrauma, 20), 20);

    const activity = Activity(id: 1, name: 'Зарядка', hp: 14);
    expect(HpService.calculateActivityEffect(activity, 0), 2);
    expect(HpService.calculateActivityEffect(activity, 99), 14);
  });

  test('HP не выше максимума и не падает ниже 1 при сумме эффектов', () {
    const disease = Disease(
      id: 'd',
      name: 'Тяжёлая',
      hp: 500,
      system: 'oncology',
    );
    const activity = Activity(id: 1, name: 'Бег', hp: 50);
    final low = HpService.applyEffects(
      100,
      user,
      const [disease],
      const {'d': 5},
      const [],
      const {},
      const [activity],
      const {1: 7},
    );
    expect(low, 1);

    final high = HpService.applyEffects(
      100,
      user,
      const [],
      const {},
      const [],
      const {},
      const [activity],
      const {1: 7},
    );
    expect(high, 100);
  });

  test('systemPercent и статус учитывают выбранные записи системы', () {
    const disease = Disease(
      id: 'd',
      name: 'Болезнь сердца',
      hp: 50,
      system: 'cardiovascular_system',
    );
    const other = Disease(
      id: 'other',
      name: 'Другая',
      hp: 50,
      system: 'skin',
    );
    final percent = HpService.systemPercent(
      maxHp: 100,
      systemId: 'cardiovascular_system',
      selectedDiseases: const [disease, other],
      diseaseParams: const {'d': 1, 'other': 5},
      selectedTraumas: const [],
      traumaParams: const {},
    );
    expect(percent, closeTo(0.9, 0.0001));
    expect(HpService.modelStateForPercent(percent), ModelState.good);
    expect(HpService.statusLabel(80, 100), 'В хорошей форме');
    expect(HpService.statusLabel(50, 100), 'Есть над чем поработать');
    expect(HpService.statusLabel(20, 100), 'Нужно восстановление');
    expect(HpService.statusLabel(50, 0), 'Нужно восстановление');
  });
}
