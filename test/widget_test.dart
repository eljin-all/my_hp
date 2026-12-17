import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/main.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  tearDown(() async {
    await AppDatabase.instance.close();
  });

  testWidgets('показывает онбординг для нового пользователя', (tester) async {
    SharedPreferences.setMockInitialValues({});
    AppDatabase.overridePath = inMemoryDatabasePath;

    await tester.pumpWidget(
      const ProviderScope(child: MyApp()),
    );
    // AuroraBackground анимирован бесконечно, поэтому pumpAndSettle не подходит.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('My HP'), findsOneWidget);
    expect(find.text('Начнём\nс тебя'), findsOneWidget);
  });
}
