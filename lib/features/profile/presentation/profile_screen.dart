import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';
import 'package:project_hp/features/diary/presentation/diary_provider.dart';
import 'package:project_hp/features/catalog/presentation/diseases_provider.dart';
import 'package:project_hp/features/emergency/presentation/emergency_provider.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/hp/presentation/hp_history_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_activities_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_traumas_provider.dart';
import 'package:project_hp/core/backup/backup_cipher.dart';
import 'package:project_hp/core/config/ai_config.dart';
import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/theme/theme_provider.dart';
import 'package:project_hp/features/ai/presentation/ai_chat_controller.dart';
import 'package:project_hp/features/calendar/presentation/health_calendar_screen.dart';
import 'package:project_hp/features/medications/presentation/medications_provider.dart';
import 'package:project_hp/features/medications/presentation/medications_screen.dart';
import 'package:project_hp/features/profile/presentation/user_provider.dart';
import 'package:project_hp/features/references/presentation/references_screens.dart';
import 'package:project_hp/features/reminders/presentation/reminders_provider.dart';
import 'package:project_hp/features/reminders/presentation/reminders_screen.dart';
import 'package:project_hp/features/reports/presentation/widgets/report_export_sheet.dart';
import 'package:project_hp/features/trends/presentation/trends_screen.dart';
import 'package:project_hp/features/weekly_summary/presentation/weekly_summary_providers.dart';
import 'package:project_hp/features/weekly_summary/presentation/weekly_summary_screen.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/utils/dialogs.dart';
import 'package:project_hp/core/utils/plural.dart';
import 'package:project_hp/features/profile/presentation/widgets/ai_settings_sheet.dart';
import 'package:project_hp/features/profile/presentation/widgets/avatar.dart';
import 'package:project_hp/features/profile/presentation/widgets/backup_passphrase_sheet.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/features/hp/presentation/widgets/interactive_hp_chart.dart';
import 'package:project_hp/features/catalog/presentation/state_list_screen.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _backupBusy = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = ref.watch(userNotifierProvider).valueOrNull;
    final avatar = ref.watch(avatarProvider).valueOrNull;
    final health = ref.watch(healthStateProvider).valueOrNull;
    final diary = ref.watch(diaryProvider).valueOrNull ?? [];
    final emergency = ref.watch(emergencySettingsProvider).valueOrNull;
    final themeMode = ref.watch(themeModeProvider);
    final medications = ref.watch(medicationsProvider).valueOrNull;
    final now = DateTime.now();
    final activeMedications = medications?.activeCount(now) ?? 0;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 140),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Профиль',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.2,
                  ),
                ),
              ),
              GlassIconButton(
                icon: Icons.edit_rounded,
                tooltip: 'Редактировать профиль',
                onTap: () => _editProfile(user),
              ),
            ],
          ),
          const SizedBox(height: 16),
          GlassContainer(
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
                      onTap: _pickAvatar,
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
                                : '${pluralRu(user.age, 'год', 'года', 'лет')} · ${user.genderLabel}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 7,
                            runSpacing: 7,
                            children: [
                              if (user != null)
                                GlassPill(
                                  label:
                                      'ИМТ ${user.bmi.toStringAsFixed(1)}',
                                  icon: Icons.monitor_weight_outlined,
                                ),
                              GlassPill(
                                label: '${health?.currentHp ?? 0}/${health?.maxHp ?? 100} HP',
                                icon: Icons.favorite_rounded,
                                color: AppPalette.pink,
                              ),
                              GlassPill(
                                label: pluralRu(
                                  diary.length,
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
                      child: _Stat(
                        value: '${health?.selectedDiseases.length ?? 0}',
                        label: 'Болезни',
                        color: AppPalette.danger,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 32,
                      color: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.5),
                    ),
                    Expanded(
                      child: _Stat(
                        value: '${health?.selectedTraumas.length ?? 0}',
                        label: 'Симптомы',
                        color: AppPalette.amber,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 32,
                      color: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.5),
                    ),
                    Expanded(
                      child: _Stat(
                        value: '${health?.selectedActivities.length ?? 0}',
                        label: 'Активности',
                        color: AppPalette.mint,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const GlassSectionTitle(title: 'Моё здоровье'),
          const SizedBox(height: 10),
          _ProfileTile(
            icon: Icons.show_chart_rounded,
            color: AppPalette.primary,
            title: 'История HP',
            subtitle: 'График состояния за неделю, месяц или год',
            trailing: '${(ref.watch(hpHistoryProvider).valueOrNull ?? []).length}',
            onTap: () => _showHpHistory(),
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.insights_rounded,
            color: AppPalette.mint,
            title: 'Тренды',
            subtitle: 'Средние значения и наблюдения за 7 или 30 дней',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const TrendsScreen()),
            ),
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.auto_awesome_rounded,
            color: AppPalette.primary,
            title: 'Итоги недели',
            subtitle: 'Сводка за неделю и план на следующую',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WeeklySummaryScreen()),
            ),
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.medical_information_rounded,
            color: AppPalette.danger,
            title: 'Мои болезни',
            subtitle: 'Диагнозы и их влияние на HP',
            trailing: '${health?.selectedDiseases.length ?? 0}',
            onTap: () => _openSelected('diseases', 'Мои болезни'),
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.healing_rounded,
            color: AppPalette.amber,
            title: 'Мои симптомы и травмы',
            subtitle: 'То, что беспокоит сейчас',
            trailing: '${health?.selectedTraumas.length ?? 0}',
            onTap: () => _openSelected('traumas', 'Мои симптомы'),
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.directions_run_rounded,
            color: AppPalette.mint,
            title: 'Мои активности',
            subtitle: 'Привычки, которые дают HP',
            trailing: '${health?.selectedActivities.length ?? 0}',
            onTap: () => _openSelected('activities', 'Мои активности'),
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.medication_rounded,
            color: AppPalette.pink,
            title: 'Лекарства и курсы',
            subtitle: activeMedications > 0
                ? 'Активных курсов: $activeMedications'
                : 'Курсы, расписание и отметки о приёме',
            trailing: medications == null || medications.courses.isEmpty
                ? null
                : '${medications.courses.length}',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const MedicationsScreen()),
            ),
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.auto_stories_rounded,
            color: AppPalette.pink,
            title: 'Дневник',
            subtitle: diary.isEmpty
                ? 'Пока нет записей'
                : 'Последняя: ${diary.first.moodEmoji} ${diary.first.date.day}.${diary.first.date.month}',
            trailing: '${diary.length}',
            onTap: () => _showDiary(diary),
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.calendar_month_rounded,
            color: AppPalette.primary,
            title: 'Календарь здоровья',
            subtitle: 'Дни с записями, настроением и HP',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const HealthCalendarScreen(),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.menu_book_rounded,
            color: AppPalette.mint,
            title: 'Справочники',
            subtitle: 'Питание, привычки, кожа, стоматология, анализы',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ReferenceHubScreen()),
            ),
          ),
          const SizedBox(height: 24),
          const GlassSectionTitle(title: 'Настройки'),
          const SizedBox(height: 10),
          GlassContainer(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Тема оформления',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _ThemeChip(
                      label: 'Система',
                      icon: Icons.brightness_auto_rounded,
                      selected: themeMode == ThemeMode.system,
                      onTap: () => ref
                          .read(themeModeProvider.notifier)
                          .setMode(ThemeMode.system),
                    ),
                    const SizedBox(width: 8),
                    _ThemeChip(
                      label: 'Светлая',
                      icon: Icons.light_mode_rounded,
                      selected: themeMode == ThemeMode.light,
                      onTap: () => ref
                          .read(themeModeProvider.notifier)
                          .setMode(ThemeMode.light),
                    ),
                    const SizedBox(width: 8),
                    _ThemeChip(
                      label: 'Тёмная',
                      icon: Icons.dark_mode_rounded,
                      selected: themeMode == ThemeMode.dark,
                      onTap: () => ref
                          .read(themeModeProvider.notifier)
                          .setMode(ThemeMode.dark),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _ProfileTile(
            icon: Icons.phone_in_talk_rounded,
            color: AppPalette.danger,
            title: 'Экстренная помощь',
            subtitle: emergency == null
                ? 'Загрузка...'
                : emergency.enabled
                    ? 'Порог ${emergency.threshold} HP · ${emergency.phone}'
                    : 'Выключено',
            onTap: () => _editEmergency(emergency),
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.notifications_active_rounded,
            color: AppPalette.amber,
            title: 'Напоминания',
            subtitle: 'Записать день, сон и самочувствие',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RemindersScreen()),
            ),
          ),
          const SizedBox(height: 10),
          _ProfileTile(
            icon: Icons.psychology_alt_rounded,
            color: AppPalette.primary,
            title: 'AI-ассистент',
            subtitle: '${AiConfig.backendLabel} · модель ${AiConfig.model}',
            onTap: () async {
              final changed = await showGlassSheet<bool>(
                context,
                builder: (_) => const AiSettingsSheet(),
              );
              if (changed == true && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Настройки AI сохранены')),
                );
              }
            },
          ),
          const SizedBox(height: 24),
          const GlassSectionTitle(title: 'Данные и приватность'),
          const SizedBox(height: 10),
          _ProfileTile(
            icon: Icons.lock_outline_rounded,
            color: AppPalette.mint,
            title: 'Экспортировать бэкап',
            subtitle: 'Зашифрованный E2E-файл: профиль, дневник, HP и AI-чаты',
            onTap: _backupBusy ? () {} : _exportBackup,
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.restore_rounded,
            color: AppPalette.primary,
            title: 'Импортировать бэкап',
            subtitle: 'Восстановить данные из зашифрованного файла',
            onTap: _backupBusy ? () {} : _importBackup,
          ),
          const SizedBox(height: 8),
          _ProfileTile(
            icon: Icons.description_rounded,
            color: AppPalette.pink,
            title: 'Отчёт для врача',
            subtitle: 'PDF или CSV за выбранный период, без пароля',
            onTap: () => showGlassSheet(
              context,
              builder: (_) => const ReportExportSheet(),
            ),
          ),
          const SizedBox(height: 24),
          GlassContainer(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'My HP · pet-проект',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Это не медицинское приложение и не замена врачу. '
                  'HP — игровая метрика, а AI может ошибаться. '
                  'Все данные хранятся локально на устройстве.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    height: 1.45,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton(
                      onPressed: _resetHealthData,
                      child: const Text(
                        'Сбросить данные здоровья',
                        style: TextStyle(color: AppPalette.danger),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'v2.0',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.35),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAvatar() async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 640,
        imageQuality: 86,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final encoded = base64Encode(bytes);
      await ref.read(profileRepositoryProvider).saveAvatar(encoded);
      ref.invalidate(avatarProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Аватар обновлён')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось выбрать фото: $error')),
      );
    }
  }

  Future<void> _editProfile(UserModel? current) async {
    final saved = await showGlassSheet<bool>(
      context,
      builder: (_) => _ProfileEditSheet(current: current),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Профиль сохранён')),
      );
    }
  }

  Future<void> _editEmergency(EmergencySettings? current) async {
    final saved = await showGlassSheet<bool>(
      context,
      builder: (_) => _EmergencyEditSheet(current: current),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Настройки экстренной помощи сохранены')),
      );
    }
  }

  void _openSelected(String type, String title) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StateListScreen(
          type: type,
          title: title,
          onlySelected: true,
        ),
      ),
    );
  }

  Future<void> _showHpHistory() async {
    final history = ref.read(hpHistoryProvider).valueOrNull ?? [];
    final health = ref.read(healthStateProvider).valueOrNull;
    var range = 1;
    await showGlassSheet(
      context,
      builder: (_) {
        return StatefulBuilder(
          builder: (context, setState) {
            final days = switch (range) {
              0 => 7,
              1 => 30,
              _ => 365,
            };
            final start = DateTime.now().subtract(Duration(days: days));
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
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      GlassChip(
                        label: ['Неделя', 'Месяц', 'Год'][i],
                        selected: range == i,
                        onTap: () => setState(() => range = i),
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
          },
        );
      },
    );
  }

  Future<void> _showDiary(List<DiaryEntry> entries) async {
    await showGlassSheet(
      context,
      builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GlassHandle(),
          Text(
            'Дневник',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            Text(
              'Пока нет записей',
              style: Theme.of(context).textTheme.bodyMedium,
            )
          else
            ...entries.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassContainer(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.moodEmoji,
                        style: const TextStyle(fontSize: 24),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${entry.date.day}.${entry.date.month} · ${entry.moodLabel}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            if (entry.note.trim().isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                entry.note,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _exportBackup() async {
    if (_backupBusy) return;
    final passphrase = await showGlassSheet<String>(
      context,
      builder: (_) => const BackupPassphraseSheet(
        mode: BackupPassphraseMode.export,
      ),
    );
    if (passphrase == null || !mounted) return;
    final backupService = ref.read(backupServiceProvider);
    final backupTransport = ref.read(backupTransportProvider);
    setState(() => _backupBusy = true);
    try {
      final bytes = await backupService.exportBytes(passphrase);
      final now = DateTime.now();
      final stamp = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}_'
          '${now.hour.toString().padLeft(2, '0')}-'
          '${now.minute.toString().padLeft(2, '0')}';
      await backupTransport.shareEncryptedBackup(
        bytes,
        fileName: 'my_hp_backup_$stamp.myhp',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Зашифрованный бэкап создан')),
        );
      }
    } on BackupException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать бэкап: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _importBackup() async {
    if (_backupBusy) return;
    try {
      final picked =
          await ref.read(backupTransportProvider).pickEncryptedBackup();
      if (picked == null || !mounted) return;
      final passphrase = await showGlassSheet<String>(
        context,
        builder: (_) => BackupPassphraseSheet(
          mode: BackupPassphraseMode.import,
          fileName: picked.name,
        ),
      );
      if (passphrase == null || !mounted) return;
      final confirmed = await showConfirmDialog(
        context,
        title: 'Заменить текущие данные?',
        message: 'Профиль, дневник, история HP, выбранные записи, лекарства '
            'и AI-чаты будут заменены содержимым бэкапа «${picked.name}».',
        confirmLabel: 'Восстановить',
      );
      if (!confirmed || !mounted) return;

      final backupService = ref.read(backupServiceProvider);
      setState(() => _backupBusy = true);
      await backupService.importBytes(
        picked.bytes,
        passphrase,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Бэкап восстановлен')),
        );
      }
      ref.invalidate(userNotifierProvider);
      ref.invalidate(avatarProvider);
      ref.invalidate(diaryProvider);
      ref.invalidate(hpHistoryProvider);
      ref.invalidate(selectedDiseasesProvider);
      ref.invalidate(selectedTraumasProvider);
      ref.invalidate(selectedActivitiesProvider);
      ref.invalidate(healthStateProvider);
      ref.invalidate(emergencySettingsProvider);
      ref.invalidate(themeModeProvider);
      ref.invalidate(aiChatControllerProvider);
      ref.invalidate(remindersProvider);
      ref.read(remindersProvider);
      ref.invalidate(medicationsProvider);
      ref.read(medicationsProvider);
      ref.invalidate(weeklyPlanProvider);
    } on BackupException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось импортировать бэкап: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _resetHealthData() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Сбросить данные здоровья?',
      message: 'Болезни, симптомы, активности и история HP будут удалены. '
          'Профиль и дневник останутся.',
      confirmLabel: 'Сбросить',
    );
    if (!confirmed) return;
    await ref.read(selectionRepositoryProvider).clearSelections();
    final hpRepo = ref.read(hpRepositoryProvider);
    await hpRepo.clearHistory();
    await hpRepo.clearReviveBonus();
    ref.invalidate(hpHistoryProvider);
    ref.invalidate(selectedDiseasesProvider);
    ref.invalidate(selectedTraumasProvider);
    ref.invalidate(selectedActivitiesProvider);
    ref.invalidate(healthStateProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Данные здоровья сброшены')),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _Stat({
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ProfileTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? trailing;
  final VoidCallback onTap;

  const _ProfileTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(15),
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color, size: 23),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null)
            GlassPill(
              label: trailing!,
              color: color,
            ),
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right_rounded,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
          ),
        ],
      ),
    );
  }
}

class _ThemeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Colors.white.withValues(
                    alpha: Theme.of(context).brightness == Brightness.dark
                        ? 0.06
                        : 0.4,
                  ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? Colors.transparent
                  : Colors.white.withValues(
                      alpha: Theme.of(context).brightness == Brightness.dark
                          ? 0.08
                          : 0.6,
                    ),
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: 18,
                color: selected
                    ? Colors.white
                    : Theme.of(context).colorScheme.onSurface,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? Colors.white
                          : Theme.of(context).colorScheme.onSurface,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileEditSheet extends ConsumerStatefulWidget {
  final UserModel? current;

  const _ProfileEditSheet({required this.current});

  @override
  ConsumerState<_ProfileEditSheet> createState() => _ProfileEditSheetState();
}

class _ProfileEditSheetState extends ConsumerState<_ProfileEditSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _ageController;
  late final TextEditingController _heightController;
  late final TextEditingController _weightController;
  late String _gender;

  @override
  void initState() {
    super.initState();
    final current = widget.current;
    _nameController = TextEditingController(text: current?.name ?? '');
    _ageController =
        TextEditingController(text: current?.age.toString() ?? '');
    _heightController = TextEditingController(
      text: current?.height.toStringAsFixed(0) ?? '',
    );
    _weightController = TextEditingController(
      text: current?.weight.toStringAsFixed(1) ?? '',
    );
    _gender = current?.gender ?? 'male';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final age = int.tryParse(_ageController.text.trim());
    final height = double.tryParse(_heightController.text.trim());
    final weight = double.tryParse(_weightController.text.trim());
    if (age == null ||
        age < 1 ||
        age > 120 ||
        height == null ||
        height < 50 ||
        height > 300 ||
        weight == null ||
        weight < 10 ||
        weight > 500) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Проверь возраст, рост и вес'),
        ),
      );
      return;
    }
    final user = UserModel(
      name: _nameController.text.trim().isEmpty
          ? 'Друг'
          : _nameController.text.trim(),
      age: age,
      height: height,
      weight: weight,
      gender: _gender,
    );
    await ref.read(userNotifierProvider.notifier).saveUser(user);
    final previousGender = widget.current?.gender;
    if (previousGender != null && previousGender != user.gender) {
      final selectionRepo = ref.read(selectionRepositoryProvider);
      final catalogRepo = ref.read(catalogRepositoryProvider);
      final ids = await selectionRepo.getDiseases();
      if (ids.isNotEmpty) {
        final validDiseases = await catalogRepo.getDiseasesByIds(
          ids,
          gender: user.gender,
        );
        final validIds = validDiseases.map((d) => d.id).toSet();
        if (validIds.length != ids.length) {
          await selectionRepo.saveDiseases(
            ids.where(validIds.contains).toList(),
          );
          ref.invalidate(selectedDiseasesProvider);
        }
      }
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const GlassHandle(),
        Text(
          'Профиль',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Имя',
            prefixIcon: Icon(Icons.person_outline_rounded),
          ),
        ),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(
              value: 'male',
              label: Text('Мужской'),
              icon: Icon(Icons.male_rounded),
            ),
            ButtonSegment(
              value: 'female',
              label: Text('Женский'),
              icon: Icon(Icons.female_rounded),
            ),
          ],
          selected: {_gender},
          onSelectionChanged: (value) {
            setState(() => _gender = value.first);
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ageController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Возраст'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _heightController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Рост, см'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _weightController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Вес, кг'),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: GlassButton(
                label: 'Отмена',
                secondary: true,
                onTap: () => Navigator.pop(context, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassButton(
                label: 'Сохранить',
                icon: Icons.check_rounded,
                onTap: _save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _EmergencyEditSheet extends ConsumerStatefulWidget {
  final EmergencySettings? current;

  const _EmergencyEditSheet({required this.current});

  @override
  ConsumerState<_EmergencyEditSheet> createState() =>
      _EmergencyEditSheetState();
}

class _EmergencyEditSheetState extends ConsumerState<_EmergencyEditSheet> {
  late final TextEditingController _phoneController;
  late final TextEditingController _thresholdController;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final current = widget.current;
    _phoneController = TextEditingController(text: current?.phone ?? '');
    _thresholdController = TextEditingController(
      text: (current?.threshold ?? 30).toString(),
    );
    _enabled = current?.enabled ?? false;
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _thresholdController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final threshold = int.tryParse(_thresholdController.text.trim());
    final phone = _phoneController.text.trim();
    if (threshold == null || threshold < 0 || threshold > 50) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Порог должен быть от 0 до 50'),
        ),
      );
      return;
    }
    if (_enabled && phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Введи номер больницы'),
        ),
      );
      return;
    }
    if (phone.isNotEmpty && !RegExp(r'^\d+$').hasMatch(phone)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Номер может содержать только цифры'),
        ),
      );
      return;
    }
    await ref.read(emergencyRepositoryProvider).saveSettings(
          enabled: _enabled,
          phone: phone,
          threshold: threshold,
        );
    ref.invalidate(emergencySettingsProvider);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const GlassHandle(),
        Text(
          'Экстренная помощь',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'Если HP опустится ниже порога, приложение предложит позвонить.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.55),
              ),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Предлагать звонок'),
          value: _enabled,
          onChanged: (value) => setState(() => _enabled = value),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Номер больницы',
            prefixIcon: Icon(Icons.phone_rounded),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _thresholdController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Порог HP (0–50)',
            prefixIcon: Icon(Icons.speed_rounded),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: GlassButton(
                label: 'Отмена',
                secondary: true,
                onTap: () => Navigator.pop(context, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassButton(
                label: 'Сохранить',
                icon: Icons.check_rounded,
                onTap: _save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
