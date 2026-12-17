import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/features/catalog/data/catalog_database.dart';
import 'package:project_hp/features/catalog/data/catalog_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late CatalogRepository repository;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    tempDir = await Directory.systemTemp.createTemp('my_hp_catalog_test_');
    CatalogDatabase.overridePath = p.join(tempDir.path, 'catalog.db');
    repository = CatalogRepository(CatalogDatabase.instance);
  });

  tearDownAll(() async {
    await CatalogDatabase.instance.close();
    CatalogDatabase.overridePath = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('загружает каталог из предсобранной SQLite-базы', () async {
    final diseases = await repository.getDiseases(
      gender: 'male',
      query: 'j10',
      limit: 10,
    );
    expect(diseases.any((d) => d.id == 'J10'), isTrue);

    final traumas = await repository.getTraumas();
    expect(traumas, hasLength(64));
    expect(traumas.any((t) => t.name == 'Головная боль'), isTrue);

    final activities = await repository.getActivities();
    expect(activities, hasLength(13));
    expect(activities.any((a) => a.name == 'Бег' && a.hp == 10), isTrue);
  });

  test('фильтрует болезни по системе, полу и списку id', () async {
    final nervous = await repository.getDiseases(
      gender: 'male',
      system: 'nervous_system',
      query: 'мигрень',
    );
    expect(nervous, isNotEmpty);
    expect(nervous.every((d) => d.system == 'nervous_system'), isTrue);
    expect(nervous.any((d) => d.id == 'G43'), isTrue);

    final byIds = await repository.getDiseasesByIds(
      ['G43', 'J10'],
      gender: 'male',
    );
    expect(byIds.map((d) => d.id).toList(), ['G43', 'J10']);

    final traumas = await repository.getTraumasByIds([52]);
    expect(traumas.single.name, 'Головная боль');
    final activities = await repository.getActivitiesByIds([1, 5]);
    expect(activities.map((a) => a.id).toList(), [1, 5]);
  });

  test('учитывает пол для записей с суффиксами _f/_m', () async {
    final femaleList = await repository.getDiseases(
      gender: 'female',
      query: 'внематочная',
    );
    expect(femaleList.any((d) => d.id == 'O00_f'), isTrue);
    final maleList = await repository.getDiseases(
      gender: 'male',
      query: 'внематочная',
    );
    expect(maleList.any((d) => d.id == 'O00_f'), isFalse);

    final femaleIds = await repository.getDiseasesByIds(
      ['A52_f'],
      gender: 'female',
    );
    expect(femaleIds.map((d) => d.id).toList(), ['A52_f']);
    final maleIds = await repository.getDiseasesByIds(
      ['A52_m'],
      gender: 'male',
    );
    expect(maleIds.map((d) => d.id).toList(), ['A52_m']);
    expect(
      await repository.getDiseasesByIds(['A52_f'], gender: 'male'),
      isEmpty,
    );
    expect(
      await repository.getDiseasesByIds(['A52_m'], gender: 'female'),
      isEmpty,
    );

    final femaleN05 = await repository.resolveDisease(
      code: 'N05',
      name: '',
      gender: 'female',
    );
    expect(femaleN05?.id, 'N05_f');
    final maleN05 = await repository.resolveDisease(
      code: 'N05',
      name: '',
      gender: 'male',
    );
    expect(maleN05?.id, 'N05_m');
    expect(
      await repository.resolveDisease(
        code: 'O00',
        name: '',
        gender: 'male',
      ),
      isNull,
    );

    final maleCandidates = await repository.findCandidates(
      text: 'поздний сифилис',
      gender: 'male',
    );
    expect(maleCandidates.diseases.any((d) => d.id == 'A52_m'), isTrue);
    expect(maleCandidates.diseases.any((d) => d.id == 'A52_f'), isFalse);
    final femaleCandidates = await repository.findCandidates(
      text: 'поздний сифилис',
      gender: 'female',
    );
    expect(femaleCandidates.diseases.any((d) => d.id == 'A52_f'), isTrue);
    expect(femaleCandidates.diseases.any((d) => d.id == 'A52_m'), isFalse);
  });

  test('пересоздаёт catalog.db при несовпадении версии ассета', () async {
    final path = CatalogDatabase.overridePath!;
    await CatalogDatabase.instance.close();
    if (await File(path).exists()) {
      await File(path).delete();
    }
    final stale = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.insert('meta', {'key': 'version', 'value': '1'});
        },
      ),
    );
    await stale.close();

    final fresh = CatalogRepository(CatalogDatabase.instance);
    final traumas = await fresh.getTraumas();
    expect(traumas, hasLength(64));
    final db = await CatalogDatabase.instance.database;
    final meta = await db.query(
      'meta',
      where: 'key = ?',
      whereArgs: ['version'],
    );
    expect(meta.single['value'], '${CatalogDatabase.catalogVersion}');
  });

  test('поиск по коду с точкой и экранирование LIKE-шаблонов', () async {
    final dotted = await repository.getDiseases(
      gender: 'male',
      query: 'G43.0',
    );
    expect(dotted.map((d) => d.id), contains('G43.0'));

    // '%' и '_' — это литеральные символы в поиске, а не LIKE-шаблоны.
    final percent = await repository.getDiseases(
      gender: 'male',
      query: '%',
    );
    expect(percent, isNotEmpty);
    expect(percent.every((d) => d.name.contains('%')), isTrue);
    expect(
      await repository.getDiseases(gender: 'male', query: '%%%'),
      isEmpty,
    );
    expect(
      await repository.getDiseases(gender: 'male', query: '___'),
      isEmpty,
    );
    final underscore = await repository.getDiseases(
      gender: 'male',
      query: '_',
    );
    expect(underscore, isNotEmpty);
    expect(underscore.every((d) => d.id.contains('_')), isTrue);
    expect(underscore.length, lessThan(500));

    expect(
      await repository.resolveDisease(
        code: '%',
        name: '',
        gender: 'male',
      ),
      isNull,
    );
    expect(
      await repository.resolveDisease(
        code: '_',
        name: '',
        gender: 'male',
      ),
      isNull,
    );
    final withStar = await repository.resolveDisease(
      code: 'J10*',
      name: '',
      gender: 'male',
    );
    expect(withStar?.id, 'J10');
  });

  test('resolveDisease находит болезнь по полному названию с запятой',
      () async {
    final byFullName = await repository.resolveDisease(
      code: '',
      name: 'Грипп, вызванный идентифицированным вирусом гриппа',
      gender: 'male',
    );
    expect(byFullName?.id, 'J10');
  });

  test('resolveDisease ищет по коду МКБ-10 и названию', () async {
    final byCode = await repository.resolveDisease(
      code: 'J10',
      name: '',
      gender: 'male',
    );
    expect(byCode?.id, 'J10');

    final byCodeWithMarkers = await repository.resolveDisease(
      code: 'G43.0',
      name: '',
      gender: 'male',
    );
    expect(byCodeWithMarkers?.id, 'G43.0');

    final byName = await repository.resolveDisease(
      code: '',
      name: 'Мигрень',
      gender: 'male',
    );
    expect(byName?.id, 'G43');

    final missing = await repository.resolveDisease(
      code: 'ZZZ999',
      name: 'ксзу абракадабра',
      gender: 'male',
    );
    expect(missing, isNull);
  });

  test('findCandidates сужает каталог запросом к SQLite', () async {
    final candidates = await repository.findCandidates(
      text: 'Сегодня болит голова',
      gender: 'male',
    );
    expect(candidates.traumas.map((t) => t.name), contains('Головная боль'));
    expect(candidates.diseases.length, lessThanOrEqualTo(28));
    expect(candidates.diseases.length, lessThan(1000));
  });
}
