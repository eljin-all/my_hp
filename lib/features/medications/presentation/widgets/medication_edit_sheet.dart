import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/utils/dialogs.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/medications/domain/services/medication_schedule.dart';

class MedicationEditResult {
  final MedicationCourse? course;
  final bool deleted;

  const MedicationEditResult.save(MedicationCourse this.course)
    : deleted = false;

  const MedicationEditResult.delete() : course = null, deleted = true;
}

class MedicationEditSheet extends ConsumerStatefulWidget {
  final MedicationCourse? initial;

  const MedicationEditSheet({super.key, this.initial});

  @override
  ConsumerState<MedicationEditSheet> createState() =>
      _MedicationEditSheetState();
}

class _MedicationEditSheetState extends ConsumerState<MedicationEditSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _dosageController;
  late final TextEditingController _notesController;
  late DateTime _startDate;
  DateTime? _endDate;
  late List<int> _times;
  late bool _remind;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _dosageController = TextEditingController(text: initial?.dosage ?? '');
    _notesController = TextEditingController(text: initial?.notes ?? '');
    final today = MedicationSchedule.dateOnly(ref.read(clockProvider).now());
    _startDate = initial?.startDate ?? today;
    _endDate = initial?.endDate;
    _times = initial == null || initial.times.isEmpty
        ? [9 * 60]
        : [...initial.sortedTimes];
    _remind = initial?.remind ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _dosageController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickStartDate() async {
    final now = ref.read(clockProvider).now();
    final first = DateTime(now.year - 3);
    final last = DateTime(now.year + 3, 12, 31);
    var initial = _startDate;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: 'Начало курса',
      cancelText: 'Отмена',
      confirmText: 'Готово',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startDate = MedicationSchedule.dateOnly(picked);
      if (_endDate != null && _endDate!.isBefore(_startDate)) {
        _endDate = _startDate;
      }
      _error = null;
    });
  }

  Future<void> _pickEndDate() async {
    final first = _startDate;
    final last = DateTime(_startDate.year + 5, 12, 31);
    var initial = _endDate ?? _startDate;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: 'Окончание курса',
      cancelText: 'Отмена',
      confirmText: 'Готово',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _endDate = MedicationSchedule.dateOnly(picked);
      _error = null;
    });
  }

  Future<void> _pickTime({int? index}) async {
    var initialMinutes = 9 * 60;
    if (index != null && index >= 0 && index < _times.length) {
      initialMinutes = _times[index];
    } else if (_times.isNotEmpty) {
      initialMinutes = (_times.last + 60).clamp(0, 1439).toInt();
    }
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: initialMinutes ~/ 60,
        minute: initialMinutes % 60,
      ),
      helpText: index == null ? 'Время приёма' : 'Изменить время',
      cancelText: 'Отмена',
      confirmText: 'Готово',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null || !mounted) return;
    final minutes = picked.hour * 60 + picked.minute;
    setState(() {
      if (index != null && index >= 0 && index < _times.length) {
        final duplicate =
            _times.any((t) => t == minutes) && _times[index] != minutes;
        if (duplicate) {
          _error = 'Это время уже добавлено';
          return;
        }
        _times[index] = minutes;
      } else {
        if (_times.contains(minutes)) {
          _error = 'Это время уже добавлено';
          return;
        }
        if (_times.length >= 8) {
          _error = 'Не больше 8 приёмов в день';
          return;
        }
        _times.add(minutes);
      }
      _times.sort();
      _error = null;
    });
  }

  void _removeTime(int index) {
    if (_times.length <= 1) {
      setState(() => _error = 'Нужно оставить хотя бы одно время приёма');
      return;
    }
    setState(() {
      _times.removeAt(index);
      _error = null;
    });
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Введите название лекарства');
      return;
    }
    if (_times.isEmpty) {
      setState(() => _error = 'Добавьте хотя бы одно время приёма');
      return;
    }
    final end = _endDate;
    if (end != null && end.isBefore(_startDate)) {
      setState(() => _error = 'Дата окончания не может быть раньше начала');
      return;
    }
    final sorted = _times.toSet().toList()..sort();
    final initial = widget.initial;
    final course = MedicationCourse(
      id: initial?.id,
      name: name,
      dosage: _dosageController.text.trim(),
      notes: _notesController.text.trim(),
      startDate: _startDate,
      endDate: end,
      times: List.unmodifiable(sorted),
      remind: _remind,
      createdAt: initial?.createdAt,
    );
    Navigator.pop(context, MedicationEditResult.save(course));
  }

  Future<void> _delete() async {
    final initial = widget.initial;
    if (initial?.id == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Удалить курс?',
      message: 'Курс «${initial!.name}» и все отметки о приёме будут удалены.',
      confirmLabel: 'Удалить',
    );
    if (!confirmed || !mounted) return;
    Navigator.pop(context, const MedicationEditResult.delete());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEditing = widget.initial?.id != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const GlassHandle(),
        Row(
          children: [
            Expanded(
              child: Text(
                isEditing ? 'Изменить курс' : 'Новый курс',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            GlassIconButton(
              icon: Icons.close_rounded,
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Название',
            hintText: 'Например, Омепразол',
            prefixIcon: Icon(Icons.medication_rounded),
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _dosageController,
          decoration: const InputDecoration(
            labelText: 'Дозировка',
            hintText: '20 мг · 1 капсула',
            prefixIcon: Icon(Icons.straighten_rounded),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Период курса',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _DateCard(
                label: 'Начало',
                value: MedicationCourse.formatDate(_startDate),
                icon: Icons.event_rounded,
                onTap: _pickStartDate,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _DateCard(
                label: 'Окончание',
                value: _endDate == null
                    ? 'Бессрочно'
                    : MedicationCourse.formatDate(_endDate!),
                icon: Icons.event_available_rounded,
                onTap: _pickEndDate,
              ),
            ),
          ],
        ),
        if (_endDate != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _endDate = null),
              child: const Text('Убрать дату окончания'),
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                'Время приёма',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              'до 8 раз в день',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _times.length; i++)
              GlassContainer(
                padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                borderRadius: BorderRadius.circular(50),
                blur: 14,
                shadow: false,
                onTap: () => _pickTime(index: i),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 16,
                      color: AppPalette.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      MedicationSchedule.timeLabel(_times[i]),
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 2),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _removeTime(i),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.close_rounded,
                          size: 15,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_times.length < 8)
              GlassChip(
                label: 'Добавить время',
                icon: Icons.add_rounded,
                onTap: () => _pickTime(),
              ),
          ],
        ),
        const SizedBox(height: 14),
        GlassContainer(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          borderRadius: BorderRadius.circular(20),
          blur: 14,
          shadow: false,
          child: Row(
            children: [
              const Icon(
                Icons.notifications_active_rounded,
                color: AppPalette.amber,
                size: 21,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Напоминать о приёме',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Локальные уведомления; тихие часы 23:00–07:00',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _remind,
                onChanged: (value) => setState(() => _remind = value),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notesController,
          maxLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Заметки',
            hintText: 'После еды, назначения врача и т.п.',
            prefixIcon: Icon(Icons.notes_rounded),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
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
                label: 'Сохранить',
                icon: Icons.check_rounded,
                onTap: _save,
              ),
            ),
          ],
        ),
        if (isEditing) ...[
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: _delete,
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: AppPalette.danger,
                size: 18,
              ),
              label: const Text(
                'Удалить курс',
                style: TextStyle(color: AppPalette.danger),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }
}

class _DateCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  const _DateCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(12),
      borderRadius: BorderRadius.circular(18),
      blur: 14,
      shadow: false,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppPalette.primary),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
