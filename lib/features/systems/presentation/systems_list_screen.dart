import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/features/systems/domain/systems.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/profile/presentation/user_provider.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/features/systems/presentation/system_view_screen.dart';

class SystemsListScreen extends ConsumerWidget {
  const SystemsListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userNotifierProvider).valueOrNull;
    final gender = user?.gender ?? 'male';
    final systems = systemsForGender(gender);
    final health = ref.watch(healthStateProvider).valueOrNull;
    final theme = Theme.of(context);

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Системы',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Смотри, как состояние организма отражается на 3D-моделях',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 130),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.78,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final system = systems[index];
                final percent = health?.systemPercent(system.id) ?? 1.0;
                return _SystemCard(
                  system: system,
                  percent: percent,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SystemViewScreen(item: system),
                      ),
                    );
                  },
                );
              },
              childCount: systems.length,
            ),
          ),
        ),
      ],
    );
  }
}

class _SystemCard extends StatelessWidget {
  final SystemInfo system;
  final double percent;
  final VoidCallback onTap;

  const _SystemCard({
    required this.system,
    required this.percent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = _status(percent);
    final statusColor = _statusColor(percent);

    return GlassContainer(
      padding: const EdgeInsets.all(10),
      borderRadius: BorderRadius.circular(26),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: RadialGradient(
                  center: Alignment.topCenter,
                  radius: 1.2,
                  colors: [
                    system.accent.withValues(alpha: 0.3),
                    system.accent.withValues(alpha: 0.04),
                  ],
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Hero(
                        tag: 'system-image-${system.id}',
                        child: Image.asset(
                          system.previewPath,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Icon(
                            system.icon,
                            size: 52,
                            color: system.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: statusColor,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            status,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            system.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${(percent * 100).round()}% ресурса',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  String _status(double value) {
    if (value > 0.7) return 'В норме';
    if (value > 0.4) return 'Внимание';
    return 'Риск';
  }

  Color _statusColor(double value) {
    if (value > 0.7) return AppPalette.mint;
    if (value > 0.4) return AppPalette.amber;
    return AppPalette.danger;
  }
}
