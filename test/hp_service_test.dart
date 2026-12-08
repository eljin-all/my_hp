import 'package:flutter_test/flutter_test.dart';
import 'package:project_hp/models/disease.dart';
import 'package:project_hp/models/user_model.dart';
import 'package:project_hp/services/hp_service.dart';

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
    final activity = {'id': 1, 'name': 'Прогулка', 'hp': 7};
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
}
