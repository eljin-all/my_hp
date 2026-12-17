import 'package:flutter/material.dart';

import 'package:project_hp/features/hp/domain/services/hp_service.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';

Future<double?> showEffectParamSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required EffectScale scale,
  double? initialValue,
}) async {
  if (scale.fixed) return 1;
  var value = (initialValue ?? scale.min.toDouble())
      .clamp(scale.min.toDouble(), scale.max.toDouble())
      .toDouble();

  final result = await showGlassSheet<double>(
    context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const GlassHandle(),
              Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.55),
                    ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      scale.label,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      value.toInt().toString(),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppPalette.primary,
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: AppPalette.primary,
                  thumbColor: Colors.white,
                  overlayColor: AppPalette.primary.withValues(alpha: 0.18),
                  inactiveTrackColor:
                      AppPalette.primary.withValues(alpha: 0.16),
                  trackHeight: 6,
                ),
                child: Slider(
                  value: value,
                  min: scale.min.toDouble(),
                  max: scale.max.toDouble(),
                  divisions: scale.divisions,
                  onChanged: (next) => setState(() => value = next),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: GlassButton(
                      label: 'Отмена',
                      secondary: true,
                      onTap: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GlassButton(
                      label: 'Готово',
                      icon: Icons.check_rounded,
                      onTap: () => Navigator.pop(context, value),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );
    },
  );
  return result;
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Удалить',
  bool danger = true,
}) async {
  final result = await showGlassDialog<bool>(
    context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                color: Theme.of(ctx)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.65),
              ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                confirmLabel,
                style: TextStyle(
                  color: danger ? AppPalette.danger : AppPalette.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  return result ?? false;
}
