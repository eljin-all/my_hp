import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/features/hp/presentation/critical_state_provider.dart';
import 'package:project_hp/features/emergency/presentation/emergency_provider.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/hp/presentation/hp_history_provider.dart';
import 'package:project_hp/core/presentation/widgets/bottom_nav.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/features/ai/presentation/ai_assistant_screen.dart';
import 'package:project_hp/features/home/presentation/home_tab.dart';
import 'package:project_hp/features/medications/presentation/medications_provider.dart';
import 'package:project_hp/features/profile/presentation/profile_screen.dart';
import 'package:project_hp/features/reminders/presentation/reminders_provider.dart';
import 'package:project_hp/features/catalog/presentation/state_screen.dart';
import 'package:project_hp/features/systems/presentation/systems_list_screen.dart';

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen>
    with WidgetsBindingObserver {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _saveHpAndCheck();
      // Синхронизируем расписание напоминаний при запуске.
      ref.read(remindersProvider);
      // И планировщик напоминаний о приёме лекарств.
      ref.read(medicationsProvider);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _saveHpAndCheck();
    }
  }

  Future<void> _saveHpAndCheck() async {
    final asyncHealth = ref.read(healthStateProvider);
    // Во время пересчёта HP (например, после «Восстановиться») провайдер
    // отдаёт loading со старым значением HP=1. Не используем его, иначе
    // экран смерти откроется повторно.
    if (asyncHealth.isLoading) return;
    final health = asyncHealth.valueOrNull;
    if (health == null) return;
    await ref.read(hpHistoryProvider.notifier).addRecord(health.currentHp);
    final latest = ref.read(healthStateProvider).valueOrNull;
    final settings = ref.read(emergencySettingsProvider).valueOrNull;
    if (latest != null && settings != null && mounted) {
      await ref
          .read(criticalStateProvider.notifier)
          .checkAndShowIfNeeded(context, latest, settings);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(healthStateProvider, (_, __) {
      _saveHpAndCheck();
    });
    ref.listen(emergencySettingsProvider, (_, __) {
      _saveHpAndCheck();
    });

    final pages = <Widget>[
      HomeTab(
        onOpenAi: () => setState(() => _currentIndex = 2),
        onOpenProfile: () => setState(() => _currentIndex = 4),
      ),
      const SystemsListScreen(),
      const AiAssistantScreen(),
      const StateScreen(),
      const ProfileScreen(),
    ];

    return GlassScaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: BottomNav(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
      ),
    );
  }
}
