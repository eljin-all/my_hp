import 'package:flutter_test/flutter_test.dart';
import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/catalog/domain/entities/catalog_candidates.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_matcher.dart';

void main() {
  final diseases = [
    Disease(
      id: 'J10',
      name: 'Грипп',
      hp: 40,
      system: 'respiratory_system',
    ),
    Disease(
      id: 'I10',
      name: 'Гипертония',
      hp: 50,
      system: 'cardiovascular_system',
    ),
  ];
  final traumas = [
    const Trauma(
      id: 52,
      name: 'Головная боль',
      minusHp: 3,
      scaleType: 0,
      system: '',
    ),
    const Trauma(
      id: 32,
      name: 'Ожоги',
      minusHp: 70,
      scaleType: 1,
      system: 'skin',
    ),
  ];
  final activities = [
    const Activity(id: 7, name: 'Бег', hp: 10),
    const Activity(id: 1, name: 'Прогулка', hp: 5),
  ];

  test('находит симптом по свободному тексту', () {
    final candidates = CatalogMatcher.find(
      text: 'Сегодня болит голова',
      diseases: diseases,
      traumas: traumas,
      activities: activities,
    );
    expect(candidates.traumas.map((e) => e.name), contains('Головная боль'));
  });

  test('находит активность и частоту', () {
    final suggestions = CatalogMatcher.localSuggestions(
      text: 'Пробежал 5 км 3 раза за неделю',
      diseases: diseases,
      traumas: traumas,
      activities: activities,
    );
    final running = suggestions.firstWhere(
      (s) => s.name == 'Бег',
      orElse: () => const CatalogLocalSuggestion(
        type: CatalogLocalSuggestionType.activity,
        id: '',
        name: '',
        param: 0,
        confidence: 0,
        reason: '',
      ),
    );
    expect(running.name, 'Бег');
    expect(running.param, 3);
  });

  test('локальный поиск не ставит диагноз без слова «диагноз»', () {
    final suggestions = CatalogMatcher.localSuggestions(
      text: 'Кажется, у меня грипп',
      diseases: diseases,
      traumas: traumas,
      activities: activities,
    );
    expect(
      suggestions.any((s) => s.type == CatalogLocalSuggestionType.disease),
      isFalse,
    );
  });

  test('локальный поиск предлагает болезнь при явном диагнозе', () {
    final suggestions = CatalogMatcher.localSuggestions(
      text: 'Врач сказал диагноз: грипп',
      diseases: diseases,
      traumas: traumas,
      activities: activities,
    );
    expect(
      suggestions.any((s) => s.type == CatalogLocalSuggestionType.disease),
      isTrue,
    );
  });

  test('resolveDisease находит болезнь по коду и названию', () {
    final catalog = [
      ...diseases,
      Disease(
        id: 'N05_f',
        name: 'Нефротический синдром',
        hp: 55,
        system: 'genitourinary_system_female',
      ),
    ];
    expect(
      CatalogMatcher.resolveDisease(
        code: 'J10',
        name: '',
        diseases: catalog,
      )?.id,
      'J10',
    );
    expect(
      CatalogMatcher.resolveDisease(
        code: 'N05',
        name: '',
        diseases: catalog,
      )?.id,
      'N05_f',
    );
    expect(
      CatalogMatcher.resolveDisease(
        code: '',
        name: 'Гипертония',
        diseases: catalog,
      )?.id,
      'I10',
    );
    expect(
      CatalogMatcher.resolveDisease(
        code: '',
        name: 'несуществующая болезнь',
        diseases: catalog,
      ),
      isNull,
    );
  });
}
