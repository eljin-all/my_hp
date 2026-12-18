import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/notifications/notification_providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/utils/dialogs.dart';
import 'package:project_hp/features/reminders/domain/entities/reminder.dart';
import 'package:project_hp/features/reminders/presentation/reminders_provider.dart';
import 'package:project_hp/features/reminders/presentation/widgets/reminder_edit_sheet.dart';

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  static const _templates = [
    Reminder(
      title: 'Записать день',
      minutes: 20 * 60,
      weekdaysMask: Reminder.allDaysMask,
    ),
    Reminder(
      title: 'Лечь спать',
      minutes: 22 * 60 + 30,
      weekdaysMask: Reminder.allDaysMask,
    ),
    Reminder(
      title: 'Проверить самочувствие',
      minutes: 10 * 60,
      weekdaysMask: Reminder.allDaysMask,
    ),
    Reminder(
      title: 'Витамины',
      minutes: 9 * 60,
      weekdaysMask: Reminder.allDaysMask,
    ),
  ];

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref, [
    Reminder? initial,
  ]) async {
    final result = await showGlassSheet<Reminder>(
      context,
      builder: (_) => ReminderEditSheet(initial: initial),
    );
    if (result == null) return;
    final service = ref.read(notificationSyncServiceProvider);
    var toSave = result;
    var granted = true;
    if (toSave.enabled) {
      granted = await service.requestPermission();
      if (!granted) toSave = toSave.copyWith(enabled: false);
    }
    final saved = await ref.read(remindersProvider.notifier).save(toSave);
    await service.syncReminder(saved);
    if (!granted && context.mounted) {
      _showPermissionSnack(context);
    }
  }

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    Reminder reminder,
    bool enabled,
  ) async {
    final service = ref.read(notificationSyncServiceProvider);
    if (enabled) {
      final granted = await service.requestPermission();
      if (!granted) {
        if (context.mounted) _showPermissionSnack(context);
        return;
      }
    }
    final saved = await ref
        .read(remindersProvider.notifier)
        .toggle(reminder, enabled);
    if (saved == null) return;
    await service.syncReminder(saved);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Reminder reminder,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Удалить напоминание?',
      message: '«${reminder.title}» больше не будет приходить.',
      confirmLabel: 'Удалить',
    );
    if (!confirmed) return;
    await ref.read(remindersProvider.notifier).delete(reminder);
    final id = reminder.id;
    if (id != null) {
      await ref.read(notificationSyncServiceProvider).cancelReminder(id);
    }
  }

  Future<void> _setQuietHours(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    await ref.read(remindersProvider.notifier).setQuietHours(enabled);
    final reminders =
        ref.read(remindersProvider).valueOrNull?.reminders ?? const [];
    await ref
        .read(notificationSyncServiceProvider)
        .syncReminders(reminders, quietHours: enabled);
  }

  void _showPermissionSnack(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Разрешите уведомления в настройках устройства, чтобы включить напоминание',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final remindersAsync = ref.watch(remindersProvider);

    return GlassScaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: GlassHeader(
              title: 'Напоминания',
              subtitle: 'Локальные уведомления на устройстве',
              onBack: () => Navigator.pop(context),
              actions: [
                GlassIconButton(
                  icon: Icons.add_rounded,
                  tooltip: 'Новое напоминание',
                  onTap: () => _openEditor(context, ref),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
              child: remindersAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => GlassContainer(
                  child: Text('Не удалось загрузить напоминания: $error'),
                ),
                data: (state) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GlassContainer(
                      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppPalette.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: const Icon(
                              Icons.bedtime_rounded,
                              color: AppPalette.primary,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Тихие часы 23:00–07:00',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Не беспокоить ночью',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: state.quietHours,
                            onChanged: (value) =>
                                _setQuietHours(context, ref, value),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (state.reminders.isEmpty)
                      GlassContainer(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Пока нет напоминаний',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Добавьте своё или выберите готовый шаблон — '
                              'уведомления приходят только с этого устройства.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                height: 1.4,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.58,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ...state.reminders.map(
                        (reminder) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _ReminderCard(
                            reminder: reminder,
                            quietHours: state.quietHours,
                            onTap: () => _openEditor(context, ref, reminder),
                            onToggle: (value) =>
                                _toggle(context, ref, reminder, value),
                            onDelete: () => _delete(context, ref, reminder),
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    Text(
                      'Шаблоны',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final template in _templates)
                          GlassChip(
                            label: '${template.title} · ${template.timeLabel}',
                            onTap: () => _openEditor(context, ref, template),
                          ),
                      ],
                    ),
                    const SizedBox(height: 120),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  final Reminder reminder;
  final bool quietHours;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  const _ReminderCard({
    required this.reminder,
    required this.quietHours,
    required this.onTap,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocked =
        reminder.enabled && quietHours && reminder.isDuringQuietHours;
    final color = reminder.enabled && !blocked
        ? AppPalette.primary
        : theme.colorScheme.onSurface.withValues(alpha: 0.4);

    return GlassContainer(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                reminder.timeLabel,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: color,
                  letterSpacing: -0.5,
                ),
              ),
              Text(
                reminder.weekdaysLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reminder.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (blocked) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Тихие часы — не будет звучать',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppPalette.amber,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Switch(value: reminder.enabled, onChanged: onToggle),
          IconButton(
            onPressed: onDelete,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: AppPalette.danger.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}
