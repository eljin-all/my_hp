import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

class TraumaParamResult {
  final double param;
  final DateTime? startedAt;
  final int? durationDays;

  const TraumaParamResult({
    required this.param,
    this.startedAt,
    this.durationDays,
  });
}

/// Лист параметров симптома: интенсивность (если есть шкала) и
/// необязательные дата начала и длительность в днях.
Future<TraumaParamResult?> showTraumaParamSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required EffectScale scale,
  double? initialParam,
  DateTime? initialStartedAt,
  int? initialDurationDays,
}) async {
  var value = (initialParam ?? scale.min.toDouble())
      .clamp(scale.min.toDouble(), scale.max.toDouble())
      .toDouble();
  DateTime? startedAt = initialStartedAt;
  final durationController = TextEditingController(
    text: initialDurationDays?.toString() ?? '',
  );
  String? error;

  final result = await showGlassSheet<TraumaParamResult>(
    context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setState) {
          Future<void> pickDate() async {
            final now = DateTime.now();
            final firstDate = DateTime(now.year - 5);
            final initial = startedAt != null &&
                    !startedAt!.isAfter(now) &&
                    !startedAt!.isBefore(firstDate)
                ? startedAt!
                : now;
            final picked = await showDatePicker(
              context: context,
              initialDate: initial,
              firstDate: firstDate,
              lastDate: now,
              helpText: 'Когда началось',
              cancelText: 'Отмена',
              confirmText: 'Готово',
            );
            if (picked == null) return;
            setState(() {
              startedAt = DateTime(picked.year, picked.month, picked.day);
              error = null;
            });
          }

          void submit() {
            final rawDuration = durationController.text.trim();
            int? days;
            if (rawDuration.isNotEmpty) {
              final parsed = int.tryParse(rawDuration);
              if (parsed == null || parsed <= 0 || parsed > 3650) {
                setState(() => error = 'Длительность: от 1 до 3650 дней');
                return;
              }
              days = parsed;
            }
            Navigator.pop(
              context,
              TraumaParamResult(
                param: value,
                startedAt: startedAt,
                durationDays: days,
              ),
            );
          }

          final startedLabel = startedAt == null
              ? 'Не указано'
              : '${startedAt!.day.toString().padLeft(2, '0')}.'
                  '${startedAt!.month.toString().padLeft(2, '0')}.'
                  '${startedAt!.year}';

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
              if (!scale.fixed) ...[
                const SizedBox(height: 18),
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
              ],
              const SizedBox(height: 12),
              GlassContainer(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                borderRadius: BorderRadius.circular(20),
                onTap: pickDate,
                child: Row(
                  children: [
                    const Icon(
                      Icons.event_rounded,
                      color: AppPalette.primary,
                      size: 21,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Начало',
                            style:
                                Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.5),
                                      fontWeight: FontWeight.w600,
                                    ),
                          ),
                          Text(
                            startedLabel,
                            style:
                                Theme.of(context).textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                          ),
                        ],
                      ),
                    ),
                    if (startedAt != null)
                      IconButton(
                        onPressed: () => setState(() => startedAt = null),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.45),
                        ),
                      )
                    else
                      Icon(
                        Icons.chevron_right_rounded,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.35),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: durationController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Длительность, дней',
                  hintText: 'Необязательно',
                  prefixIcon: Icon(Icons.hourglass_bottom_rounded),
                  suffixText: 'дн.',
                ),
                onChanged: (_) {
                  if (error != null) setState(() => error = null);
                },
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
              const SizedBox(height: 18),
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
                      onTap: submit,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          );
        },
      );
    },
  );
  durationController.dispose();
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
