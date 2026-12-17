import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/diary/presentation/diary_provider.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/hp/presentation/hp_history_provider.dart';
import 'package:project_hp/features/profile/presentation/user_provider.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/profile/presentation/widgets/avatar.dart';
import 'package:project_hp/features/diary/presentation/widgets/diary_entry_sheet.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/features/home/presentation/widgets/health_card.dart';
import 'package:project_hp/features/hp/presentation/widgets/interactive_hp_chart.dart';

class HomeTab extends ConsumerStatefulWidget {
  final VoidCallback? onOpenAi;
  final VoidCallback? onOpenProfile;

  const HomeTab({super.key, this.onOpenAi, this.onOpenProfile});

  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<HomeTab> {
  int _rangeIndex = 1;
  int? _selectedPointIndex;

  List<HpRecord> get _filteredHistory {
    final history = ref.watch(hpHistoryProvider).valueOrNull ?? [];
    if (history.isEmpty) return [];
    final now = DateTime.now();
    final days = switch (_rangeIndex) {
      0 => 7,
      1 => 30,
      _ => 365,
    };
    final start = now.subtract(Duration(days: days));
    return history.where((record) {
      return record.time.isAfter(start) ||
          record.time.isAtSameMomentAs(start);
    }).toList();
  }

  Future<void> _openDiarySheet() async {
    final saved = await showGlassSheet<bool>(
      context,
      builder: (_) => const DiaryEntrySheet(),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Запись добавлена в дневник')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final userAsync = ref.watch(userNotifierProvider);
    final user = userAsync.valueOrNull;
    final avatar = ref.watch(avatarProvider).valueOrNull;
    final diary = ref.watch(diaryProvider).valueOrNull ?? [];
    final health = ref.watch(healthStateProvider).valueOrNull;
    final history = _filteredHistory;
    final currentHp = health?.currentHp ?? 0;
    final maxHp = health?.maxHp ?? 100;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 130),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(
                base64Image: avatar,
                name: user?.name ?? 'Я',
                size: 46,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _greeting(),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.55),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _formatDate(DateTime.now()),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              GlassIconButton(
                icon: Icons.notifications_none_rounded,
                tooltip: 'Напоминания скоро появятся',
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Напоминания появятся в следующей версии'),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 18),
          HealthCard(onLogDay: _openDiarySheet),
          const SizedBox(height: 24),
          GlassSectionTitle(
            title: 'Дневник',
            action: diary.isEmpty ? null : 'Все записи',
            onAction: diary.isEmpty
                ? null
                : () => _showAllDiary(context, diary),
          ),
          const SizedBox(height: 10),
          if (diary.isEmpty)
            _EmptyDiaryCard(onTap: _openDiarySheet)
          else
            ...diary.take(3).map((entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _DiaryTile(
                    entry: entry,
                    onTap: () => _showEntryDetail(entry),
                    onLongPress: () => _confirmDelete(entry),
                  ),
                )),
          const SizedBox(height: 18),
          GlassSectionTitle(
            title: 'Динамика HP',
            action: 'Профиль',
            onAction: widget.onOpenProfile,
          ),
          const SizedBox(height: 10),
          GlassContainer(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'История состояния',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    _RangeSelector(
                      value: _rangeIndex,
                      onChanged: (value) => setState(() {
                        _rangeIndex = value;
                        _selectedPointIndex = null;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 205,
                  child: history.isEmpty
                      ? Center(
                          child: Text(
                            'Пока нет истории. Запиши день или измени здоровье.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                        )
                      : InteractiveHpChart(
                          history: history,
                          currentHp: currentHp,
                          maxHp: maxHp,
                          onPointSelected: (index) => setState(
                            () => _selectedPointIndex = index,
                          ),
                        ),
                ),
                if (_selectedPointIndex != null &&
                    _selectedPointIndex! < history.length)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 8),
                    child: Text(
                      '${history[_selectedPointIndex!].hp} HP · '
                      '${_formatDateTime(history[_selectedPointIndex!].time)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.55),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          GlassContainer(
            padding: const EdgeInsets.all(18),
            tint: AppPalette.primary,
            onTap: widget.onOpenAi,
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppPalette.primary, AppPalette.pink],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppPalette.primary.withValues(alpha: 0.3),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AI-разбор дня',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Опиши, что было, — ассистент предложит записи',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.56),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 5) return 'Доброй ночи';
    if (hour < 12) return 'Доброе утро';
    if (hour < 18) return 'Добрый день';
    return 'Добрый вечер';
  }

  String _formatDate(DateTime date) {
    const months = [
      'января',
      'февраля',
      'марта',
      'апреля',
      'мая',
      'июня',
      'июля',
      'августа',
      'сентября',
      'октября',
      'ноября',
      'декабря',
    ];
    return '${date.day} ${months[date.month - 1]}';
  }

  String _formatDateTime(DateTime date) {
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.day}.${date.month}.${date.year} · $hour:$minute';
  }

  Future<void> _showEntryDetail(DiaryEntry entry) async {
    await showGlassSheet(
      context,
      builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GlassHandle(),
          Row(
            children: [
              Text(entry.moodEmoji, style: const TextStyle(fontSize: 34)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.moodLabel,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    Text(
                      _formatDateTime(entry.date),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.5),
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          GlassContainer(
            padding: const EdgeInsets.all(16),
            child: Text(
              entry.note.trim().isEmpty ? 'Без заметки' : entry.note,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.75),
                  ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              GlassPill(
                label: 'Энергия ${entry.energy}/5',
                icon: Icons.bolt_rounded,
                color: AppPalette.amber,
              ),
              const SizedBox(width: 8),
              GlassPill(
                label: 'Сон ${entry.sleepHours.toStringAsFixed(1)} ч',
                icon: Icons.bedtime_rounded,
                color: AppPalette.primary,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  label: 'Удалить',
                  icon: Icons.delete_outline_rounded,
                  secondary: true,
                  onTap: () {
                    Navigator.pop(context);
                    _confirmDelete(entry);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  label: 'Закрыть',
                  onTap: () => Navigator.pop(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(DiaryEntry entry) async {
    final confirmed = await showGlassDialog<bool>(
      context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Удалить запись?',
            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Запись от ${_formatDateTime(entry.date)} исчезнет из дневника.',
            style: Theme.of(ctx).textTheme.bodyMedium,
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Отмена'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text(
                  'Удалить',
                  style: TextStyle(color: AppPalette.danger),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(diaryProvider.notifier).deleteEntry(entry.id);
    }
  }

  void _showAllDiary(BuildContext context, List<DiaryEntry> entries) {
    showGlassSheet(
      context,
      builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GlassHandle(),
          Text(
            'Все записи',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 12),
          ...entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _DiaryTile(entry: entry),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiaryTile extends StatelessWidget {
  final DiaryEntry entry;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _DiaryTile({required this.entry, this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasNote = entry.note.trim().isNotEmpty;
    return GlassContainer(
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: entry.moodColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Center(
              child: Text(
                entry.moodEmoji,
                style: const TextStyle(fontSize: 23),
              ),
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
                      entry.moodLabel,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${entry.date.day}.${entry.date.month}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.45),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  hasNote ? entry.note : 'Без заметки',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface
                        .withValues(alpha: hasNote ? 0.7 : 0.4),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _MiniStat(
                      icon: Icons.bolt_rounded,
                      label: '${entry.energy}/5',
                    ),
                    const SizedBox(width: 12),
                    _MiniStat(
                      icon: Icons.bedtime_rounded,
                      label: '${entry.sleepHours.toStringAsFixed(1)} ч',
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
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MiniStat({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(
          icon,
          size: 13,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
        ),
        const SizedBox(width: 3),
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

class _EmptyDiaryCard extends StatelessWidget {
  final VoidCallback onTap;

  const _EmptyDiaryCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(20),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(17),
            ),
            child: Icon(
              Icons.auto_stories_rounded,
              color: theme.colorScheme.primary,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Начни с одной записи',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Настроение, сон, энергия и заметка — всё в одном месте',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.add_circle_rounded,
            color: theme.colorScheme.primary,
            size: 26,
          ),
        ],
      ),
    );
  }
}

class _RangeSelector extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _RangeSelector({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: GlassChip(
              label: ['Нед', 'Мес', 'Год'][i],
              selected: value == i,
              onTap: () => onChanged(i),
            ),
          ),
      ],
    );
  }
}
