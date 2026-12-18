import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/notifications/notification_providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/medications/domain/services/medication_schedule.dart';
import 'package:project_hp/features/medications/presentation/medications_provider.dart';
import 'package:project_hp/features/medications/presentation/widgets/medication_cards.dart';
import 'package:project_hp/features/medications/presentation/widgets/medication_edit_sheet.dart';

class MedicationsScreen extends ConsumerStatefulWidget {
  const MedicationsScreen({super.key});

  @override
  ConsumerState<MedicationsScreen> createState() => _MedicationsScreenState();
}

class _MedicationsScreenState extends ConsumerState<MedicationsScreen> {
  final Set<String> _busy = <String>{};

  Future<void> _openEditor([MedicationCourse? initial]) async {
    final result = await showGlassSheet<MedicationEditResult>(
      context,
      builder: (_) => MedicationEditSheet(initial: initial),
    );
    if (result == null || !mounted) return;
    try {
      final service = ref.read(notificationSyncServiceProvider);
      if (result.deleted) {
        final id = initial?.id;
        if (id == null) return;
        await ref.read(medicationsProvider.notifier).delete(id);
        await service.cancelMedication(id);
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Курс удалён')));
        return;
      }
      var course = result.course;
      if (course == null) return;
      var permissionGranted = true;
      if (course.remind) {
        permissionGranted = await service.requestPermission();
        if (!permissionGranted) {
          course = course.copyWith(remind: false);
        }
      }
      final saved = await ref.read(medicationsProvider.notifier).save(course);
      await service.syncMedicationCourse(saved);
      if (!mounted) return;
      final base = initial == null ? 'Курс добавлен' : 'Курс обновлён';
      final message = permissionGranted
          ? base
          : '$base, но уведомления запрещены — напоминания выключены';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось сохранить курс: $error')),
      );
    }
  }

  Future<void> _toggleDose({
    required int medicationId,
    required DateTime date,
    required int minutes,
    required bool taken,
  }) async {
    final key = '$medicationId:${MedicationSchedule.dateKey(date)}:$minutes';
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    try {
      await ref
          .read(medicationsProvider.notifier)
          .toggleIntake(
            medicationId: medicationId,
            date: date,
            minutes: minutes,
            taken: taken,
          );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось сохранить отметку: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final coursesAsync = ref.watch(medicationsProvider);
    final now = ref.watch(clockProvider).now();

    return GlassScaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: GlassHeader(
              title: 'Лекарства и курсы',
              subtitle: 'Расписание, напоминания и отметки',
              onBack: () => Navigator.pop(context),
              actions: [
                GlassIconButton(
                  icon: Icons.add_rounded,
                  tooltip: 'Новый курс',
                  onTap: () => _openEditor(),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
              child: coursesAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => GlassContainer(
                  child: Text('Не удалось загрузить лекарства: $error'),
                ),
                data: (state) => _buildContent(context, state, theme, now),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    MedicationsState state,
    ThemeData theme,
    DateTime now,
  ) {
    final plan = state.todayPlan(now);
    final sortedCourses = MedicationSchedule.sortCourses(state.courses, now);
    final recentIntakes = state.recentIntakes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MedicationSectionHeader(
          title: 'Сегодня',
          trailing:
              '${MedicationCourse.formatDate(now)} · '
              '${plan.takenCount}/${plan.total}',
          trailingColor: plan.allTaken && plan.total > 0
              ? AppPalette.mint
              : null,
        ),
        const SizedBox(height: 8),
        if (plan.slots.isEmpty)
          GlassContainer(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppPalette.primary.withValues(alpha: 0.14),
                      ),
                      child: const Icon(
                        Icons.medication_outlined,
                        color: AppPalette.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        state.courses.isEmpty
                            ? 'Курсов пока нет'
                            : 'На сегодня приёмов нет',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  state.courses.isEmpty
                      ? 'Добавьте лекарство, дозировку и расписание — приложение '
                            'напомнит о приёме и покажет отметки.'
                      : 'Активные курсы закончились или ещё не начались. '
                            'Все курсы собраны ниже.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    height: 1.4,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                if (state.courses.isEmpty) ...[
                  const SizedBox(height: 14),
                  GlassButton(
                    label: 'Добавить курс',
                    icon: Icons.add_rounded,
                    onTap: () => _openEditor(),
                  ),
                ],
              ],
            ),
          )
        else
          GlassContainer(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            borderRadius: BorderRadius.circular(24),
            child: Column(
              children: [
                for (var i = 0; i < plan.slots.length; i++) ...[
                  MedicationDoseTile(
                    slot: plan.slots[i],
                    busy: _busy.contains(
                      '${plan.slots[i].course.id}:'
                      '${MedicationSchedule.dateKey(plan.day)}:'
                      '${plan.slots[i].minutes}',
                    ),
                    onTap: () {
                      final id = plan.slots[i].course.id;
                      if (id == null) return;
                      _toggleDose(
                        medicationId: id,
                        date: plan.day,
                        minutes: plan.slots[i].minutes,
                        taken: !plan.slots[i].taken,
                      );
                    },
                  ),
                  if (i < plan.slots.length - 1)
                    Divider(
                      height: 1,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.08,
                      ),
                    ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 22),
        MedicationSectionHeader(
          title: 'Все курсы',
          trailing: '${state.courses.length}',
        ),
        const SizedBox(height: 8),
        if (sortedCourses.isEmpty)
          GlassContainer(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Добавленные лекарства и курсы появятся здесь.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          )
        else
          ...sortedCourses.map(
            (course) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: MedicationCourseCard(
                course: course,
                now: now,
                adherence: MedicationSchedule.adherenceFor(
                  course: course,
                  intakes: state.intakes,
                  now: now,
                ),
                onTap: () => _openEditor(course),
              ),
            ),
          ),
        if (recentIntakes.isNotEmpty) ...[
          const SizedBox(height: 14),
          MedicationSectionHeader(
            title: 'История приёмов',
            trailing: '${state.intakes.length}',
          ),
          const SizedBox(height: 8),
          GlassContainer(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            borderRadius: BorderRadius.circular(22),
            child: Column(
              children: [
                for (var i = 0; i < recentIntakes.length; i++) ...[
                  IntakeHistoryTile(
                    intake: recentIntakes[i],
                    course: state.courseById(recentIntakes[i].medicationId),
                  ),
                  if (i < recentIntakes.length - 1)
                    Divider(
                      height: 1,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.08,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          'Напоминания приходят локально и не звучат в тихие часы '
          '23:00–07:00. Приложение не назначает лечение и не заменяет врача; '
          'отметки входят в зашифрованный бэкап.',
          style: theme.textTheme.labelSmall?.copyWith(
            height: 1.4,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }
}
