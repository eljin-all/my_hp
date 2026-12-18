import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/core/app/main_screen.dart';
import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/notifications/notification_providers.dart';
import 'package:project_hp/core/presentation/widgets/bottom_nav.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/time/clock.dart';
import 'package:project_hp/features/ai/presentation/ai_assistant_screen.dart';
import 'package:project_hp/features/catalog/data/catalog_database.dart';
import 'package:project_hp/features/medications/presentation/medications_screen.dart';
import 'package:project_hp/features/profile/presentation/profile_screen.dart';
import 'package:project_hp/features/references/presentation/references_screens.dart';
import 'package:project_hp/features/reminders/domain/entities/reminder.dart';
import 'package:project_hp/features/reminders/domain/services/reminder_scheduler.dart';
import 'package:project_hp/features/reminders/presentation/reminders_screen.dart';
import 'package:project_hp/features/weekly_summary/presentation/weekly_summary_screen.dart';

class _FakeScheduler implements ReminderScheduler {
  final List<Reminder> scheduled = [];
  final List<int> cancelled = [];
  final List<int> scheduledMeds = [];
  final List<int> cancelledMeds = [];

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> scheduleReminder(Reminder reminder) async {
    scheduled.add(reminder);
  }

  @override
  Future<void> cancelReminder(int reminderId) async {
    cancelled.add(reminderId);
  }

  @override
  Future<void> scheduleMedicationReminder({
    required int medicationId,
    required int slotIndex,
    required String title,
    required String body,
    required int minutes,
  }) async {
    scheduledMeds.add(medicationId);
  }

  @override
  Future<void> cancelMedicationReminder(int medicationId) async {
    cancelledMeds.add(medicationId);
  }
}

Future<void> _pumpUntil(
  WidgetTester tester,
  Finder finder, {
  int attempts = 30,
}) async {
  for (var i = 0; i < attempts; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  expect(finder, findsWidgets);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  final clock = FixedClock(DateTime(2026, 12, 18, 12));

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    tempDir = await Directory.systemTemp.createTemp('my_hp_ui_smoke_');
    CatalogDatabase.overridePath = p.join(tempDir.path, 'catalog.db');
    // Заранее копируем ассет каталога, чтобы реальный I/O не ждал внутри
    // fake-async зоны widget-тестов.
    await CatalogDatabase.instance.database;
  });

  tearDownAll(() async {
    await CatalogDatabase.instance.close();
    CatalogDatabase.overridePath = null;
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await AppDatabase.instance.close();
    AppDatabase.overridePath = inMemoryDatabasePath;
    SharedPreferences.setMockInitialValues({});
    clock.set(DateTime(2026, 12, 18, 12));
  });

  tearDown(() async {
    await AppDatabase.instance.close();
  });

  Widget buildApp(Widget child, {List<Override> overrides = const []}) {
    return ProviderScope(
      overrides: [clockProvider.overrideWithValue(clock), ...overrides],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: child,
      ),
    );
  }

  testWidgets('ProfileScreen: профиль открывается без запуска планировщика', (
    tester,
  ) async {
    final fake = _FakeScheduler();
    await tester.pumpWidget(
      buildApp(
        const Scaffold(body: ProfileScreen()),
        overrides: [reminderSchedulerProvider.overrideWithValue(fake)],
      ),
    );
    await _pumpUntil(tester, find.text('Лекарства и курсы'));

    expect(find.text('Профиль'), findsOneWidget);
    expect(find.text('Справочники'), findsOneWidget);
    expect(find.text('Настройки'), findsOneWidget);
    expect(fake.scheduled, isEmpty);
    expect(fake.cancelled, isEmpty);
    expect(fake.scheduledMeds, isEmpty);
    expect(fake.cancelledMeds, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'ReferenceListScreen: поиск по справочнику через family-провайдер',
    (tester) async {
      await tester.pumpWidget(buildApp(const ReferenceListScreen()));
      await _pumpUntil(tester, find.text('Гречка отварная'));

      expect(find.text('Продукты и вода'), findsOneWidget);
      expect(find.textContaining('Ориентир по воде'), findsOneWidget);
      expect(find.text('Гречка отварная'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'курин');
      await tester.pump(const Duration(milliseconds: 250));
      await _pumpUntil(tester, find.text('Куриная грудка отварная'));
      expect(find.text('Гречка отварная'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('MedicationsScreen: пустое состояние и открытие редактора', (
    tester,
  ) async {
    final fake = _FakeScheduler();
    await tester.pumpWidget(
      buildApp(
        const MedicationsScreen(),
        overrides: [reminderSchedulerProvider.overrideWithValue(fake)],
      ),
    );
    await _pumpUntil(tester, find.text('Курсов пока нет'));

    expect(find.text('Лекарства и курсы'), findsOneWidget);
    expect(fake.scheduledMeds, isEmpty);
    expect(fake.cancelledMeds, isEmpty);

    await tester.tap(find.text('Добавить курс'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Новый курс'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'RemindersScreen: тихие часы и пустое состояние без планирования',
    (tester) async {
      final fake = _FakeScheduler();
      await tester.pumpWidget(
        buildApp(
          const RemindersScreen(),
          overrides: [reminderSchedulerProvider.overrideWithValue(fake)],
        ),
      );
      await _pumpUntil(tester, find.text('Пока нет напоминаний'));

      expect(find.text('Напоминания'), findsOneWidget);
      expect(find.text('Тихие часы 23:00–07:00'), findsOneWidget);
      expect(fake.scheduled, isEmpty);
      expect(fake.cancelled, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('WeeklySummaryScreen: календарная неделя и план на следующую', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp(const WeeklySummaryScreen()));
    await _pumpUntil(tester, find.text('14.12.2026 — 20.12.2026'));

    expect(find.text('14.12.2026 — 20.12.2026'), findsOneWidget);
    expect(find.text('План на следующую неделю'), findsOneWidget);
    expect(find.text('21.12.2026 — 27.12.2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AiAssistantScreen: приветствие и пустой диалог', (tester) async {
    await tester.pumpWidget(
      buildApp(const Scaffold(body: AiAssistantScreen())),
    );
    await _pumpUntil(tester, find.textContaining('Привет!'));

    expect(find.text('AI-ассистент'), findsOneWidget);
    expect(find.text('Что было сегодня?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MainScreen: вкладки строятся лениво и сохраняют состояние', (
    tester,
  ) async {
    final fake = _FakeScheduler();
    await tester.pumpWidget(
      buildApp(
        const MainScreen(),
        overrides: [reminderSchedulerProvider.overrideWithValue(fake)],
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(ProfileScreen), findsNothing);
    final profileNav = find.descendant(
      of: find.byType(BottomNav),
      matching: find.text('Профиль'),
    );
    await tester.tap(profileNav);
    await _pumpUntil(tester, find.text('Лекарства и курсы'));
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
