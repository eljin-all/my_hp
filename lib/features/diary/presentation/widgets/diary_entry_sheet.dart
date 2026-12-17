import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/features/diary/presentation/diary_provider.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';

class DiaryEntrySheet extends ConsumerStatefulWidget {
  /// Если задано, запись сохраняется на этот календарный день.
  final DateTime? date;

  const DiaryEntrySheet({super.key, this.date});

  @override
  ConsumerState<DiaryEntrySheet> createState() => _DiaryEntrySheetState();
}

class _DiaryEntrySheetState extends ConsumerState<DiaryEntrySheet> {
  final _noteController = TextEditingController();
  int _mood = 4;
  int _energy = 4;
  double _sleep = 7.5;
  bool _saving = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final selected = widget.date;
    final now = DateTime.now();
    final date = selected == null
        ? null
        : DateTime(
            selected.year,
            selected.month,
            selected.day,
            now.hour,
            now.minute,
            now.second,
          );
    await ref.read(diaryProvider.notifier).addEntry(
          mood: _mood,
          energy: _energy,
          sleepHours: _sleep,
          note: _noteController.text,
          date: date,
        );
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const GlassHandle(),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Как прошёл день?',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Пара деталей — и дневник станет живее',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
              GlassIconButton(
                icon: Icons.close_rounded,
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Настроение',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(5, (index) {
              final value = index + 1;
              const emojis = ['😞', '😕', '😐', '🙂', '🤩'];
              final selected = _mood == value;
              return GestureDetector(
                onTap: () => setState(() => _mood = value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 58,
                  height: 62,
                  decoration: BoxDecoration(
                    color: selected
                        ? theme.colorScheme.primary.withValues(alpha: 0.18)
                        : Colors.white.withValues(
                            alpha: theme.brightness == Brightness.dark
                                ? 0.06
                                : 0.4,
                          ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: selected
                          ? theme.colorScheme.primary.withValues(alpha: 0.55)
                          : Colors.white.withValues(
                              alpha: theme.brightness == Brightness.dark
                                  ? 0.08
                                  : 0.6,
                            ),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      emojis[index],
                      style: TextStyle(fontSize: selected ? 30 : 25),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 20),
          _SliderRow(
            icon: Icons.bolt_rounded,
            title: 'Энергия',
            value: '$_energy / 5',
            color: AppPalette.amber,
            child: Slider(
              value: _energy.toDouble(),
              min: 1,
              max: 5,
              divisions: 4,
              onChanged: (value) => setState(() => _energy = value.round()),
            ),
          ),
          const SizedBox(height: 6),
          _SliderRow(
            icon: Icons.bedtime_rounded,
            title: 'Сон',
            value: '${_sleep.toStringAsFixed(1)} ч',
            color: AppPalette.primary,
            child: Slider(
              value: _sleep,
              min: 0,
              max: 12,
              divisions: 24,
              onChanged: (value) => setState(() => _sleep = value),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _noteController,
            minLines: 3,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Что запомнилось? Что сделал? Как себя чувствуешь?',
              prefixIcon: Padding(
                padding: EdgeInsets.only(bottom: 52),
                child: Icon(Icons.edit_note_rounded),
              ),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: GlassButton(
              label: 'Сохранить запись',
              icon: Icons.check_rounded,
              loading: _saving,
              onTap: _save,
            ),
          ),
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color color;
  final Widget child;

  const _SliderRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              value,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: color,
            thumbColor: Colors.white,
            overlayColor: color.withValues(alpha: 0.18),
            inactiveTrackColor: color.withValues(alpha: 0.18),
            trackHeight: 5,
          ),
          child: child,
        ),
      ],
    );
  }
}
