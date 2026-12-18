import 'package:flutter/material.dart';

import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/utils/plural.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';
import 'package:project_hp/features/profile/presentation/widgets/avatar.dart';
import 'package:project_hp/features/profile/presentation/widgets/profile_components.dart';

class ProfileHeaderCard extends StatelessWidget {
  final UserModel? user;
  final String? avatar;
  final HealthState? health;
  final int diaryCount;
  final VoidCallback onPickAvatar;

  const ProfileHeaderCard({
    super.key,
    required this.user,
    required this.avatar,
    required this.health,
    required this.diaryCount,
    required this.onPickAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(20),
      borderRadius: BorderRadius.circular(32),
      strong: true,
      child: Column(
        children: [
          Row(
            children: [
              UserAvatar(
                base64Image: avatar,
                name: user?.name ?? 'Я',
                size: 78,
                onTap: onPickAvatar,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.name ?? 'Друг',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.7,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      user == null
                          ? 'Заполни профиль'
                          : '${pluralRu(user!.age, 'год', 'года', 'лет')} · ${user!.genderLabel}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        if (user != null)
                          GlassPill(
                            label: 'ИМТ ${user!.bmi.toStringAsFixed(1)}',
                            icon: Icons.monitor_weight_outlined,
                          ),
                        GlassPill(
                          label:
                              '${health?.currentHp ?? 0}/${health?.maxHp ?? 100} HP',
                          icon: Icons.favorite_rounded,
                          color: AppPalette.primary,
                        ),
                        GlassPill(
                          label: pluralRu(
                            diaryCount,
                            'запись',
                            'записи',
                            'записей',
                          ),
                          icon: Icons.auto_stories_rounded,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: ProfileStat(
                  value: '${health?.selectedDiseases.length ?? 0}',
                  label: 'Болезни',
                  color: AppPalette.primary,
                ),
              ),
              Container(
                width: 1,
                height: 32,
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
              Expanded(
                child: ProfileStat(
                  value: '${health?.selectedTraumas.length ?? 0}',
                  label: 'Симптомы',
                  color: AppPalette.primary,
                ),
              ),
              Container(
                width: 1,
                height: 32,
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
              Expanded(
                child: ProfileStat(
                  value: '${health?.selectedActivities.length ?? 0}',
                  label: 'Активности',
                  color: AppPalette.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
