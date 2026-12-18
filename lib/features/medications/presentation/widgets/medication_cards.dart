import 'package:flutter/material.dart';

import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/medications/domain/entities/medication_intake.dart';
import 'package:project_hp/features/medications/domain/services/medication_schedule.dart';

class MedicationSectionHeader extends StatelessWidget {
  final String title;
  final String? trailing;
  final Color? trailingColor;

  const MedicationSectionHeader({
    super.key,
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

class MedicationDoseTile extends StatelessWidget {
  final DoseSlot slot;
  final bool busy;
  final VoidCallback onTap;

  const MedicationDoseTile({
    super.key,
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
                color: taken ? AppPalette.mint : color.withValues(alpha: 0.14),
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
                            ? theme.colorScheme.onPrimary
                            : theme.colorScheme.onSurface,
                      ),
                    )
                  : Icon(
                      taken ? Icons.check_rounded : Icons.medication_rounded,
                      size: 20,
                      color: taken ? theme.colorScheme.onPrimary : color,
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
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.55,
                        ),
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

class MedicationCourseCard extends StatelessWidget {
  final MedicationCourse course;
  final DateTime now;
  final CourseAdherence adherence;
  final VoidCallback onTap;

  const MedicationCourseCard({
    super.key,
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
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.7,
                          ),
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
              MedicationMetaLine(
                icon: Icons.date_range_rounded,
                text: course.periodLabel,
              ),
              MedicationMetaLine(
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
                      backgroundColor: theme.colorScheme.onSurface.withValues(
                        alpha: 0.08,
                      ),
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

class IntakeHistoryTile extends StatelessWidget {
  final MedicationIntake intake;
  final MedicationCourse? course;

  const IntakeHistoryTile({
    super.key,
    required this.intake,
    required this.course,
  });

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

class MedicationMetaLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const MedicationMetaLine({super.key, required this.icon, required this.text});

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
