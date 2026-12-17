import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/hp/presentation/dead_screen.dart';
import 'package:project_hp/features/emergency/data/emergency_service.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/features/emergency/presentation/emergency_provider.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';

final criticalStateProvider =
    StateNotifierProvider<CriticalStateNotifier, int?>((ref) {
  return CriticalStateNotifier(ref);
});

class CriticalStateNotifier extends StateNotifier<int?> {
  CriticalStateNotifier(this._ref) : super(null);

  final Ref _ref;
  bool _dialogOpen = false;
  bool _deathScreenOpen = false;
  int? _lastCallHp;

  Future<void> checkAndShowIfNeeded(
    BuildContext context,
    HealthState state,
    EmergencySettings settings,
  ) async {
    if (!context.mounted) return;

    if (state.currentHp == 1) {
      if (_deathScreenOpen || _dialogOpen) return;
      _deathScreenOpen = true;
      final revived = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => DeadScreen(
            canCall: settings.enabled && settings.phone.isNotEmpty,
            phone: settings.phone,
          ),
        ),
      );
      _deathScreenOpen = false;
      if (revived == true) {
        await _ref.read(hpRepositoryProvider).saveReviveBonus(10);
        _lastCallHp = null;
        _ref.invalidate(healthStateProvider);
      }
      return;
    }

    final canWarn = settings.enabled &&
        settings.phone.isNotEmpty &&
        state.currentHp <= settings.threshold;

    if (!canWarn) {
      _lastCallHp = null;
      return;
    }

    if (_dialogOpen || _lastCallHp == state.currentHp) return;
    _lastCallHp = state.currentHp;
    _dialogOpen = true;

    final call = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('HP ниже вашего порога'),
        content: Text(
          'Сейчас ${state.currentHp} из ${state.maxHp} HP. '
          'Позвонить в больницу?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Не сейчас'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Позвонить'),
          ),
        ],
      ),
    );
    _dialogOpen = false;
    if (call == true) {
      await EmergencyService.makeEmergencyCall(settings.phone);
    }
  }
}
