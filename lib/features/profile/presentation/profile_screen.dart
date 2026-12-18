import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:project_hp/core/backup/backup_cipher.dart';
import 'package:project_hp/core/config/ai_config.dart';
import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/notifications/notification_providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/theme/theme_provider.dart';
import 'package:project_hp/core/utils/dialogs.dart';
import 'package:project_hp/features/ai/presentation/ai_chat_controller.dart';
import 'package:project_hp/features/catalog/presentation/diseases_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_activities_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_traumas_provider.dart';
import 'package:project_hp/features/diary/presentation/diary_provider.dart';
import 'package:project_hp/features/emergency/presentation/emergency_provider.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/hp/presentation/hp_history_provider.dart';
import 'package:project_hp/features/medications/domain/entities/medication_summary.dart';
import 'package:project_hp/features/medications/presentation/medications_provider.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';
import 'package:project_hp/features/profile/presentation/profile_navigation.dart';
import 'package:project_hp/features/profile/presentation/user_provider.dart';
import 'package:project_hp/features/profile/presentation/widgets/ai_settings_sheet.dart';
import 'package:project_hp/features/profile/presentation/widgets/backup_passphrase_sheet.dart';
import 'package:project_hp/features/profile/presentation/widgets/diary_entries_sheet.dart';
import 'package:project_hp/features/profile/presentation/widgets/emergency_edit_sheet.dart';
import 'package:project_hp/features/profile/presentation/widgets/hp_history_sheet.dart';
import 'package:project_hp/features/profile/presentation/widgets/profile_components.dart';
import 'package:project_hp/features/profile/presentation/widgets/profile_edit_sheet.dart';
import 'package:project_hp/features/profile/presentation/widgets/profile_header_card.dart';
import 'package:project_hp/features/reminders/presentation/reminders_provider.dart';
import 'package:project_hp/features/reports/presentation/widgets/report_export_sheet.dart';
import 'package:project_hp/features/weekly_summary/domain/entities/weekly_summary.dart';
import 'package:project_hp/features/weekly_summary/presentation/weekly_summary_providers.dart';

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
    final hpCount = ref.watch(hpHistoryProvider).valueOrNull?.length ?? 0;
    final medicationSummary =
        ref.watch(medicationSummaryProvider).valueOrNull ??
        const MedicationSummary();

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
          ProfileHeaderCard(
            user: user,
            avatar: avatar,
            health: health,
            diaryCount: diary.length,
            onPickAvatar: _pickAvatar,
          ),
          const SizedBox(height: 24),
          const GlassSectionTitle(title: 'Моё здоровье'),
          const SizedBox(height: 10),
          ProfileTile(
            icon: Icons.show_chart_rounded,
            color: AppPalette.primary,
            title: 'История HP',
            subtitle: 'График состояния за неделю, месяц или год',
            trailing: '$hpCount',
            onTap: () =>
                showGlassSheet(context, builder: (_) => const HpHistorySheet()),
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.insights_rounded,
            color: AppPalette.primary,
            title: 'Тренды',
            subtitle: 'Средние значения и наблюдения за 7 или 30 дней',
            onTap: () => ProfileNavigation.openTrends(context),
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.auto_awesome_rounded,
            color: AppPalette.primary,
            title: 'Итоги недели',
            subtitle: 'Сводка за неделю и план на следующую',
            onTap: () => ProfileNavigation.openWeeklySummary(context),
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.medical_information_rounded,
            color: AppPalette.primary,
            title: 'Мои болезни',
            subtitle: 'Диагнозы и их влияние на HP',
            trailing: '${health?.selectedDiseases.length ?? 0}',
            onTap: () {
              ProfileNavigation.openSelected(
                context,
                'diseases',
                'Мои болезни',
              );
            },
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.healing_rounded,
            color: AppPalette.primary,
            title: 'Мои симптомы и травмы',
            subtitle: 'То, что беспокоит сейчас',
            trailing: '${health?.selectedTraumas.length ?? 0}',
            onTap: () {
              ProfileNavigation.openSelected(
                context,
                'traumas',
                'Мои симптомы',
              );
            },
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.directions_run_rounded,
            color: AppPalette.primary,
            title: 'Мои активности',
            subtitle: 'Привычки, которые дают HP',
            trailing: '${health?.selectedActivities.length ?? 0}',
            onTap: () {
              ProfileNavigation.openSelected(
                context,
                'activities',
                'Мои активности',
              );
            },
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.medication_rounded,
            color: AppPalette.primary,
            title: 'Лекарства и курсы',
            subtitle: medicationSummary.activeCourses > 0
                ? 'Активных курсов: ${medicationSummary.activeCourses}'
                : 'Курсы, расписание и отметки о приёме',
            trailing: medicationSummary.totalCourses == 0
                ? null
                : '${medicationSummary.totalCourses}',
            onTap: () => ProfileNavigation.openMedications(context),
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.auto_stories_rounded,
            color: AppPalette.primary,
            title: 'Дневник',
            subtitle: diary.isEmpty
                ? 'Пока нет записей'
                : 'Последняя: ${diary.first.moodEmoji} ${diary.first.date.day}.${diary.first.date.month}',
            trailing: '${diary.length}',
            onTap: () => showGlassSheet(
              context,
              builder: (_) => DiaryEntriesSheet(entries: diary),
            ),
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.calendar_month_rounded,
            color: AppPalette.primary,
            title: 'Календарь здоровья',
            subtitle: 'Дни с записями, настроением и HP',
            onTap: () => ProfileNavigation.openCalendar(context),
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.menu_book_rounded,
            color: AppPalette.primary,
            title: 'Справочники',
            subtitle: 'Питание, привычки, кожа, стоматология, анализы',
            onTap: () => ProfileNavigation.openReferences(context),
          ),
          const SizedBox(height: 24),
          const GlassSectionTitle(title: 'Настройки'),
          const SizedBox(height: 10),
          const ProfileThemeCard(),
          const SizedBox(height: 10),
          ProfileTile(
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
          ProfileTile(
            icon: Icons.notifications_active_rounded,
            color: AppPalette.primary,
            title: 'Напоминания',
            subtitle: 'Записать день, сон и самочувствие',
            onTap: () => ProfileNavigation.openReminders(context),
          ),
          const SizedBox(height: 10),
          ProfileTile(
            icon: Icons.psychology_alt_rounded,
            color: AppPalette.primary,
            title: 'AI-ассистент',
            subtitle: '${AiConfig.backendLabel} · модель ${AiConfig.model}',
            onTap: _openAiSettings,
          ),
          const SizedBox(height: 24),
          const GlassSectionTitle(title: 'Данные и приватность'),
          const SizedBox(height: 10),
          ProfileTile(
            icon: Icons.lock_outline_rounded,
            color: AppPalette.primary,
            title: 'Экспортировать бэкап',
            subtitle: 'Зашифрованный E2E-файл: профиль, дневник, HP и AI-чаты',
            onTap: _backupBusy ? () {} : _exportBackup,
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.restore_rounded,
            color: AppPalette.primary,
            title: 'Импортировать бэкап',
            subtitle: 'Восстановить данные из зашифрованного файла',
            onTap: _backupBusy ? () {} : _importBackup,
          ),
          const SizedBox(height: 8),
          ProfileTile(
            icon: Icons.description_rounded,
            color: AppPalette.primary,
            title: 'Отчёт для врача',
            subtitle: 'PDF или CSV за выбранный период, без пароля',
            onTap: () => showGlassSheet(
              context,
              builder: (_) => const ReportExportSheet(),
            ),
          ),
          const SizedBox(height: 24),
          ProfileFooter(onReset: _resetHealthData, resetEnabled: !_backupBusy),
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Аватар обновлён')));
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
      builder: (_) => ProfileEditSheet(current: current),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Профиль сохранён')));
    }
  }

  Future<void> _editEmergency(EmergencySettings? current) async {
    final saved = await showGlassSheet<bool>(
      context,
      builder: (_) => EmergencyEditSheet(current: current),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Настройки экстренной помощи сохранены')),
      );
    }
  }

  Future<void> _openAiSettings() async {
    final changed = await showGlassSheet<bool>(
      context,
      builder: (_) => const AiSettingsSheet(),
    );
    if (changed == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Настройки AI сохранены')));
    }
  }

  Future<void> _exportBackup() async {
    if (_backupBusy) return;
    final passphrase = await showGlassSheet<String>(
      context,
      builder: (_) =>
          const BackupPassphraseSheet(mode: BackupPassphraseMode.export),
    );
    if (passphrase == null || !mounted) return;
    final backupService = ref.read(backupServiceProvider);
    final backupTransport = ref.read(backupTransportProvider);
    setState(() => _backupBusy = true);
    try {
      final bytes = await backupService.exportBytes(passphrase);
      final now = ref.read(clockProvider).now();
      final stamp =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-'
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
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
      final picked = await ref
          .read(backupTransportProvider)
          .pickEncryptedBackup();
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
        message:
            'Профиль, дневник, история HP, выбранные записи, лекарства '
            'и AI-чаты будут заменены содержимым бэкапа «${picked.name}».',
        confirmLabel: 'Восстановить',
      );
      if (!confirmed || !mounted) return;

      final backupService = ref.read(backupServiceProvider);
      setState(() => _backupBusy = true);
      await backupService.importBytes(picked.bytes, passphrase);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Бэкап восстановлен')));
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
      ref.invalidate(medicationsProvider);
      ref.invalidate(medicationSummaryProvider);
      final planWeek = nextWeekStartOf(ref.read(clockProvider).now());
      ref.invalidate(weeklyPlanProvider(planWeek));
      try {
        await ref.read(notificationSyncServiceProvider).syncAll();
      } catch (_) {
        // Уведомления синхронизируются при следующем запуске.
      }
    } on BackupException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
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
      message:
          'Болезни, симптомы, активности и история HP будут удалены. '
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
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Данные здоровья сброшены')));
  }
}
