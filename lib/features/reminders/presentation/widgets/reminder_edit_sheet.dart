import 'package:flutter/material.dart';

import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/reminders/domain/entities/reminder.dart';

class ReminderEditSheet extends StatefulWidget {
  final Reminder? initial;

  const ReminderEditSheet({super.key, this.initial});

  @override
  State<ReminderEditSheet> createState() => _ReminderEditSheetState();
}

class _ReminderEditSheetState extends State<ReminderEditSheet> {
  late final TextEditingController _titleController;
  late int _minutes;
  late int _mask;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _titleController = TextEditingController(text: initial?.title ?? '');
    _minutes = initial?.minutes ?? 20 * 60;
    _mask = initial?.weekdaysMask ?? Reminder.allDaysMask;
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _minutes ~/ 60, minute: _minutes % 60),
      helpText: 'Время напоминания',
      cancelText: 'Отмена',
      confirmText: 'Готово',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _minutes = picked.hour * 60 + picked.minute);
  }

  void _toggleDay(int index) {
    setState(() {
      _mask ^= 1 << index;
      _error = null;
    });
  }

  void _save() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Введите название напоминания');
      return;
    }
    if (_mask == 0) {
      setState(() => _error = 'Выберите хотя бы один день недели');
      return;
    }
    final initial = widget.initial;
    final reminder = Reminder(
      id: initial?.id,
      title: title,
      minutes: _minutes,
      weekdaysMask: _mask,
      enabled: initial?.enabled ?? true,
      createdAt: initial?.createdAt,
    );
    Navigator.pop(context, reminder);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = TimeOfDay(hour: _minutes ~/ 60, minute: _minutes % 60);
    final timeLabel =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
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
                isEditing ? 'Изменить напоминание' : 'Новое напоминание',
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
          controller: _titleController,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Название',
            prefixIcon: Icon(Icons.edit_note_rounded),
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
        ),
        const SizedBox(height: 12),
        GlassContainer(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          borderRadius: BorderRadius.circular(20),
          onTap: _pickTime,
          child: Row(
            children: [
              const Icon(Icons.schedule_rounded, color: AppPalette.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Время',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                timeLabel,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: AppPalette.primary,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Дни недели',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < 7; i++)
              GestureDetector(
                onTap: () => _toggleDay(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (_mask & (1 << i)) != 0
                        ? theme.colorScheme.primary
                        : Colors.white.withValues(
                            alpha: theme.brightness == Brightness.dark
                                ? 0.08
                                : 0.45,
                          ),
                    border: Border.all(
                      color: Colors.white.withValues(
                        alpha: theme.brightness == Brightness.dark
                            ? 0.12
                            : 0.7,
                      ),
                    ),
                  ),
                  child: Text(
                    Reminder.weekdayShort[i],
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: (_mask & (1 << i)) != 0
                          ? Colors.white
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            GlassChip(
              label: 'Каждый день',
              selected: _mask == Reminder.allDaysMask,
              onTap: () => setState(() => _mask = Reminder.allDaysMask),
            ),
            GlassChip(
              label: 'Будни',
              selected: _mask == Reminder.workdaysMask,
              onTap: () => setState(() => _mask = Reminder.workdaysMask),
            ),
            GlassChip(
              label: 'Выходные',
              selected: _mask == Reminder.weekendMask,
              onTap: () => setState(() => _mask = Reminder.weekendMask),
            ),
          ],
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
        const SizedBox(height: 16),
      ],
    );
  }
}
