import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/notifications/notification_providers.dart';
import 'package:project_hp/core/presentation/widgets/bottom_nav.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/features/ai/presentation/ai_assistant_screen.dart';
import 'package:project_hp/features/catalog/presentation/state_screen.dart';
import 'package:project_hp/features/emergency/presentation/emergency_provider.dart';
import 'package:project_hp/features/home/presentation/home_tab.dart';
import 'package:project_hp/features/hp/presentation/critical_state_provider.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/hp/presentation/hp_history_provider.dart';
import 'package:project_hp/features/profile/presentation/profile_screen.dart';
import 'package:project_hp/features/systems/presentation/systems_list_screen.dart';

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  final Set<int> _visitedTabs = {0};

  void _selectTab(int index) {
    setState(() {
      _currentIndex = index;
      _visitedTabs.add(index);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _saveHpAndCheck();
      _syncNotifications();
    });
  }

  Future<void> _syncNotifications() async {
    try {
      await ref.read(notificationSyncServiceProvider).syncAll();
    } catch (_) {
      // Не блокируем запуск приложения из-за планировщика уведомлений.
    }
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
      _syncNotifications();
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

    // Вкладки строятся лениво при первом открытии, но затем сохраняют
    // состояние в IndexedStack.
    final pages = <Widget>[
      _visitedTabs.contains(0)
          ? HomeTab(
              onOpenAi: () => _selectTab(2),
              onOpenProfile: () => _selectTab(4),
            )
          : const SizedBox.shrink(),
      _visitedTabs.contains(1)
          ? const SystemsListScreen()
          : const SizedBox.shrink(),
      _visitedTabs.contains(2)
          ? const AiAssistantScreen()
          : const SizedBox.shrink(),
      _visitedTabs.contains(3) ? const StateScreen() : const SizedBox.shrink(),
      _visitedTabs.contains(4)
          ? const ProfileScreen()
          : const SizedBox.shrink(),
    ];

    return GlassScaffold(
      body: IndexedStack(index: _currentIndex, children: pages),
      bottomNavigationBar: BottomNav(
        currentIndex: _currentIndex,
        onTap: _selectTab,
      ),
    );
  }
}
