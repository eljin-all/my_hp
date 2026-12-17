import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/hp/domain/services/hp_service.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/utils/plural.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/features/hp/presentation/widgets/hp_ring.dart';

class HealthCard extends ConsumerWidget {
  final VoidCallback? onLogDay;

  const HealthCard({super.key, this.onLogDay});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final healthAsync = ref.watch(healthStateProvider);

    return healthAsync.when(
      loading: () => const _HealthSkeleton(),
      error: (error, _) => GlassContainer(
        child: Text('Не удалось рассчитать HP: $error'),
      ),
      data: (state) => _HealthContent(state: state, onLogDay: onLogDay),
    );
  }
}

class _HealthContent extends StatelessWidget {
  final HealthState state;
  final VoidCallback? onLogDay;

  const _HealthContent({required this.state, this.onLogDay});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = state.user;
    final status = HpService.statusLabel(state.currentHp, state.maxHp);
    final percent = state.maxHp <= 0 ? 0.0 : state.currentHp / state.maxHp;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      borderRadius: BorderRadius.circular(34),
      strong: true,
      tint: percent <= 0.4
          ? AppPalette.danger
          : percent <= 0.7
              ? AppPalette.amber
              : AppPalette.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: percent <= 0.4
                                ? AppPalette.danger
                                : percent <= 0.7
                                    ? AppPalette.amber
                                    : AppPalette.mint,
                            boxShadow: [
                              BoxShadow(
                                color: (percent <= 0.4
                                        ? AppPalette.danger
                                        : percent <= 0.7
                                            ? AppPalette.amber
                                            : AppPalette.mint)
                                    .withValues(alpha: 0.5),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          status,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.62),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      user == null ? 'Твой HP' : 'Привет, ${user.name}',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.7,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user == null
                          ? 'Заполни профиль, чтобы начать'
                          : '${pluralRu(user.age, 'год', 'года', 'лет')} · ИМТ ${user.bmi.toStringAsFixed(1)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
              HpRing(
                currentHp: state.currentHp,
                maxHp: state.maxHp,
                size: 136,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TweenAnimationBuilder<int>(
                      tween: IntTween(begin: 0, end: state.currentHp),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) {
                        return Text(
                          '$value',
                          style: theme.textTheme.displaySmall?.copyWith(
                            fontWeight: FontWeight.w900,
                            height: 1,
                            letterSpacing: -2,
                          ),
                        );
                      },
                    ),
                    Text(
                      'из ${state.maxHp}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.5),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              GlassPill(
                label: pluralRu(
                  state.selectedDiseases.length,
                  'болезнь',
                  'болезни',
                  'болезней',
                ),
                icon: Icons.medical_information_rounded,
              ),
              GlassPill(
                label: pluralRu(
                  state.selectedTraumas.length,
                  'симптом',
                  'симптома',
                  'симптомов',
                ),
                icon: Icons.healing_rounded,
              ),
              GlassPill(
                label: pluralRu(
                  state.selectedActivities.length,
                  'активность',
                  'активности',
                  'активностей',
                ),
                icon: Icons.directions_run_rounded,
              ),
              if (state.reviveBonus > 0)
                GlassPill(
                  label: 'восстановление +${state.reviveBonus}',
                  icon: Icons.bolt_rounded,
                  color: AppPalette.mint,
                ),
            ],
          ),
          if (onLogDay != null) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: GlassButton(
                label: 'Записать день',
                icon: Icons.add_rounded,
                onTap: onLogDay,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HealthSkeleton extends StatelessWidget {
  const _HealthSkeleton();

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      borderRadius: BorderRadius.circular(34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 120,
            height: 14,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: 210,
            height: 34,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.22),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  children: [
                    Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
