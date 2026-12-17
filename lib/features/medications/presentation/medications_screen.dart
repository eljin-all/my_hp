import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/medications/domain/entities/medication_intake.dart';
import 'package:project_hp/features/medications/domain/services/medication_schedule.dart';
import 'package:project_hp/features/medications/presentation/medications_provider.dart';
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
      if (result.deleted) {
        final id = initial?.id;
        if (id == null) return;
        await ref.read(medicationsProvider.notifier).delete(id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Курс удалён')),
        );
        return;
      }
      final course = result.course;
      if (course == null) return;
      final outcome =
          await ref.read(medicationsProvider.notifier).save(course);
      if (!mounted) return;
      final base = initial == null ? 'Курс добавлен' : 'Курс обновлён';
      final message = outcome.permissionGranted
          ? base
          : '$base, но уведомления запрещены — напоминания выключены';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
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
      await ref.read(medicationsProvider.notifier).toggleIntake(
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
                data: (state) => _buildContent(context, state, theme),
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
  ) {
    final now = DateTime.now();
    final plan = state.todayPlan(now);
    final sortedCourses = _sortCourses(state.courses, now);
    final recentIntakes = MedicationSchedule.recentIntakes(state.intakes);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title: 'Сегодня',
          trailing: '${MedicationCourse.formatDate(now)} · '
              '${plan.takenCount}/${plan.total}',
          trailingColor:
              plan.allTaken && plan.total > 0 ? AppPalette.mint : null,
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
                  _DoseTile(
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
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.08),
                    ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 22),
        _SectionHeader(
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
              child: _CourseCard(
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
          _SectionHeader(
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
                  _IntakeHistoryTile(
                    intake: recentIntakes[i],
                    course: state.courseById(recentIntakes[i].medicationId),
                  ),
                  if (i < recentIntakes.length - 1)
                    Divider(
                      height: 1,
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.08),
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

  static List<MedicationCourse> _sortCourses(
    List<MedicationCourse> courses,
    DateTime now,
  ) {
    int rank(MedicationCourse course) {
      if (course.isFinishedOn(now)) return 2;
      if (course.isPlannedOn(now)) return 1;
      return 0;
    }

    final list = [...courses]..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        if (byRank != 0) return byRank;
        if (rank(a) == 0) {
          final aTime = a.times.isEmpty ? 1440 : a.sortedTimes.first;
          final bTime = b.times.isEmpty ? 1440 : b.sortedTimes.first;
          final byTime = aTime.compareTo(bTime);
          if (byTime != 0) return byTime;
        }
        if (rank(a) == 2) {
          final aEnd = a.endDate ?? DateTime(0);
          final bEnd = b.endDate ?? DateTime(0);
          final byEnd = bEnd.compareTo(aEnd);
          if (byEnd != 0) return byEnd;
        }
        final byStart = a.startDate.compareTo(b.startDate);
        if (byStart != 0) return byStart;
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });
    return list;
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? trailing;
  final Color? trailingColor;

  const _SectionHeader({
    required this.title,
    this.trailing,
    this.trailingColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ),
        if (trailing != null)
          GlassPill(
            label: trailing!,
            color: trailingColor ?? AppPalette.primary,
            filled: trailingColor != null,
          ),
      ],
    );
  }
}

class _DoseTile extends StatelessWidget {
  final DoseSlot slot;
  final bool busy;
  final VoidCallback onTap;

  const _DoseTile({
    required this.slot,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final taken = slot.taken;
    final color = taken
        ? AppPalette.mint
        : (slot.isPast
            ? AppPalette.amber
            : theme.colorScheme.onSurface.withValues(alpha: 0.4));
    final dosage = slot.course.dosage.trim();
    final notes = slot.course.notes.trim();
    final details = [
      if (dosage.isNotEmpty) dosage,
      if (notes.isNotEmpty) notes,
    ].join(' · ');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: busy ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color:
                    taken ? AppPalette.mint : color.withValues(alpha: 0.14),
                border: Border.all(
                  color: color.withValues(alpha: taken ? 0.0 : 0.45),
                ),
              ),
              child: busy
                  ? Padding(
                      padding: const EdgeInsets.all(11),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: taken
                            ? Colors.white
                            : theme.colorScheme.onSurface,
                      ),
                    )
                  : Icon(
                      taken ? Icons.check_rounded : Icons.medication_rounded,
                      size: 20,
                      color: taken ? Colors.white : color,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        slot.timeLabel,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          slot.course.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              slot.stateLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  final MedicationCourse course;
  final DateTime now;
  final CourseAdherence adherence;
  final VoidCallback onTap;

  const _CourseCard({
    required this.course,
    required this.now,
    required this.adherence,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = course.statusLabel(now);
    final statusColor = status == 'Активен'
        ? AppPalette.mint
        : (status == 'Запланирован' ? AppPalette.primary : AppPalette.amber);
    final ratio = adherence.ratio;
    final dosage = course.dosage.trim();
    final notes = course.notes.trim();
    return GlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(22),
      tint: status == 'Активен' ? null : statusColor,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: statusColor.withValues(alpha: 0.16),
                ),
                child: Icon(
                  Icons.medication_rounded,
                  color: statusColor,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            course.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GlassPill(
                          label: status,
                          color: statusColor,
                          filled: status == 'Активен',
                        ),
                      ],
                    ),
                    if (dosage.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        dosage,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color:
                              theme.colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 5,
            children: [
              _MetaLine(
                icon: Icons.date_range_rounded,
                text: course.periodLabel,
              ),
              _MetaLine(
                icon: course.remind
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_off_rounded,
                text: course.remind
                    ? '${course.timesLabel} · напоминания'
                    : course.timesLabel,
              ),
            ],
          ),
          if (adherence.dueCount > 0 && ratio != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(50),
                    child: LinearProgressIndicator(
                      value: ratio.clamp(0.0, 1.0).toDouble(),
                      minHeight: 5,
                      color: AppPalette.mint,
                      backgroundColor:
                          theme.colorScheme.onSurface.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${adherence.takenCount}/${adherence.dueCount} · '
                  '${adherence.percent}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ],
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              notes,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                height: 1.35,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.58),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _IntakeHistoryTile extends StatelessWidget {
  final MedicationIntake intake;
  final MedicationCourse? course;

  const _IntakeHistoryTile({required this.intake, required this.course});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = course?.name ?? 'Лекарство';
    final dosage = course?.dosage.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            size: 18,
            color: AppPalette.mint,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (dosage.isNotEmpty)
                  Text(
                    dosage,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${MedicationCourse.formatDate(intake.date)} · '
            '${MedicationSchedule.timeLabel(intake.minutes)}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _MetaLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 14,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
