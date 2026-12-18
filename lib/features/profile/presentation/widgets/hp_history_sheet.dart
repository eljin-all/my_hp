import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/hp/presentation/hp_history_provider.dart';
import 'package:project_hp/features/hp/presentation/widgets/interactive_hp_chart.dart';

class HpHistorySheet extends ConsumerStatefulWidget {
  const HpHistorySheet({super.key});

  @override
  ConsumerState<HpHistorySheet> createState() => _HpHistorySheetState();
}

class _HpHistorySheetState extends ConsumerState<HpHistorySheet> {
  int _range = 1;

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(hpHistoryProvider).valueOrNull ?? [];
    final health = ref.watch(healthStateProvider).valueOrNull;
    final days = switch (_range) {
      0 => 7,
      1 => 30,
      _ => 365,
    };
    final start = ref.read(clockProvider).now().subtract(Duration(days: days));
    final filtered = history.where((record) {
      return record.time.isAfter(start);
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const GlassHandle(),
        Text(
          'История HP',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              GlassChip(
                label: ['Неделя', 'Месяц', 'Год'][i],
                selected: _range == i,
                onTap: () => setState(() => _range = i),
              ),
              if (i < 2) const SizedBox(width: 8),
            ],
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 250,
          child: filtered.length < 2
              ? Center(
                  child: Text(
                    'Пока мало данных',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              : InteractiveHpChart(
                  history: filtered,
                  currentHp: health?.currentHp ?? 0,
                  maxHp: health?.maxHp ?? 100,
                ),
        ),
      ],
    );
  }
}
