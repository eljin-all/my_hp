import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/disease.dart';
import '../providers/diseases_provider.dart';
import '../providers/health_state_provider.dart';
import '../providers/selected_activities_provider.dart';
import '../providers/selected_traumas_provider.dart';
import '../services/hp_service.dart';
import '../theme/app_theme.dart';
import '../utils/dialogs.dart';
import '../utils/search_cache.dart';
import '../widgets/glass.dart';

class StateListScreen extends ConsumerStatefulWidget {
  final String type;
  final String? title;
  final bool onlySelected;

  const StateListScreen({
    super.key,
    required this.type,
    this.title,
    this.onlySelected = false,
  });

  @override
  ConsumerState<StateListScreen> createState() => _StateListScreenState();
}

class _StateListScreenState extends ConsumerState<StateListScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _searchQuery = '';
  bool _showOnlySelected = false;

  @override
  void initState() {
    super.initState();
    _showOnlySelected = widget.onlySelected;
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      setState(() => _searchQuery = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final health = ref.watch(healthStateProvider).valueOrNull;
    final theme = Theme.of(context);
    final meta = _metaForType(widget.type);

    final query = _searchQuery.trim().toLowerCase();
    final filtered = _filterRaw(
      health,
      query: query,
      onlySelected: _showOnlySelected,
    );
    final selectedCount = switch (widget.type) {
      'diseases' => health?.selectedDiseaseIds.length ?? 0,
      'traumas' => health?.selectedTraumaIds.length ?? 0,
      'activities' => health?.selectedActivityIds.length ?? 0,
      _ => 0,
    };

    return GlassScaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: GlassHeader(
              title: widget.title ?? meta.title,
              subtitle: meta.subtitle,
              onBack: () => Navigator.pop(context),
              actions: [
                GlassPill(
                  label: '$selectedCount',
                  color: meta.color,
                  filled: true,
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Поиск...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _searchDebounce?.cancel();
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                    onChanged: _onSearchChanged,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      GlassChip(
                        label: 'Все',
                        selected: !_showOnlySelected,
                        onTap: () => setState(() => _showOnlySelected = false),
                      ),
                      const SizedBox(width: 8),
                      GlassChip(
                        label: 'Выбрано',
                        selected: _showOnlySelected,
                        onTap: () => setState(() => _showOnlySelected = true),
                      ),
                      const Spacer(),
                      Text(
                        '${filtered.length}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.4),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (filtered.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: GlassContainer(
                  child: Text(
                    'Здесь пока пусто',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 130),
              sliver: SliverList.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  // Собираем запись и считаем эффект HP только для видимых
                  // строк, а не для всех 15 тысяч болезней сразу.
                  final entry = _entryFor(filtered[index], health);
                  return _EntryTile(
                    entry: entry,
                    color: meta.color,
                    onTap: () => _handleTap(entry),
                    onRemove: entry.selected ? () => _remove(entry) : null,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  List<Object> _filterRaw(
    dynamic health, {
    required String query,
    required bool onlySelected,
  }) {
    if (health == null) return const [];

    bool matches(String id, String name, bool selected) {
      if (onlySelected && !selected) return false;
      if (query.isEmpty) return true;
      return lowerCached(name).contains(query) ||
          lowerCached(id).contains(query);
    }

    switch (widget.type) {
      case 'diseases':
        final selected =
            (health.selectedDiseaseIds as List<String>).toSet();
        final result = <Object>[];
        for (final disease in health.allDiseases as List<Disease>) {
          if (matches(
            disease.id,
            disease.name,
            selected.contains(disease.id),
          )) {
            result.add(disease);
          }
        }
        return result;
      case 'traumas':
        final selected = (health.selectedTraumaIds as List<int>).toSet();
        final result = <Object>[];
        for (final trauma in health.allTraumas as List<Map<String, dynamic>>) {
          final id = trauma['id'] as int;
          if (matches(
            id.toString(),
            trauma['name'] as String,
            selected.contains(id),
          )) {
            result.add(trauma);
          }
        }
        return result;
      case 'activities':
        final selected = (health.selectedActivityIds as List<int>).toSet();
        final result = <Object>[];
        for (final activity
            in health.allActivities as List<Map<String, dynamic>>) {
          final id = activity['id'] as int;
          if (matches(
            id.toString(),
            activity['name'] as String,
            selected.contains(id),
          )) {
            result.add(activity);
          }
        }
        return result;
      default:
        return const [];
    }
  }

  _Entry _entryFor(Object raw, dynamic health) {
    switch (widget.type) {
      case 'diseases':
        final disease = raw as Disease;
        final selected =
            (health.selectedDiseaseIds as List<String>).contains(disease.id);
        final param =
            (health.diseaseParams as Map<String, double>)[disease.id] ?? 1.0;
        final effect =
            HpService.calculateDiseaseEffect(disease, param).round();
        return _Entry(
          id: disease.id,
          name: disease.name,
          selected: selected,
          param: param,
          scale: HpService.diseaseScale(disease),
          effect: -effect,
          type: widget.type,
        );
      case 'traumas':
        final trauma = raw as Map<String, dynamic>;
        final id = trauma['id'] as int;
        final selected =
            (health.selectedTraumaIds as List<int>).contains(id);
        final param = (health.traumaParams as Map<int, double>)[id] ?? 1.0;
        final effect =
            HpService.calculateTraumaEffect(trauma, param).round();
        final scale = HpService.traumaScale(trauma);
        return _Entry(
          id: id.toString(),
          name: trauma['name'] as String,
          selected: selected,
          param: param,
          scale: scale,
          effect: -effect,
          type: widget.type,
          fixed: scale.fixed,
        );
      case 'activities':
        final activity = raw as Map<String, dynamic>;
        final id = activity['id'] as int;
        final selected =
            (health.selectedActivityIds as List<int>).contains(id);
        final param = (health.activityParams as Map<int, double>)[id] ?? 1.0;
        final effect =
            HpService.calculateActivityEffect(activity, param).round();
        return _Entry(
          id: id.toString(),
          name: activity['name'] as String,
          selected: selected,
          param: param,
          scale: HpService.activityScale(activity),
          effect: effect,
          type: widget.type,
        );
      default:
        throw StateError('Unknown state type: ${widget.type}');
    }
  }

  Future<void> _handleTap(_Entry entry) async {
    if (entry.selected) {
      if (entry.fixed) {
        await _remove(entry);
        return;
      }
      final value = await showEffectParamSheet(
        context,
        title: entry.name,
        subtitle: 'Изменить параметр',
        scale: entry.scale,
        initialValue: entry.param,
      );
      if (value != null) {
        await _updateParam(entry, value);
      }
      return;
    }

    if (entry.fixed) {
      await _select(entry, 1);
      return;
    }

    final value = await showEffectParamSheet(
      context,
      title: entry.name,
      subtitle: 'Насколько это влияет на состояние?',
      scale: entry.scale,
    );
    if (value == null) return;
    await _select(entry, value);
  }

  Future<void> _select(_Entry entry, double value) async {
    switch (widget.type) {
      case 'diseases':
        await ref
            .read(selectedDiseasesProvider.notifier)
            .select(entry.id, param: value);
        break;
      case 'traumas':
        await ref
            .read(selectedTraumasProvider.notifier)
            .select(int.parse(entry.id), param: value);
        break;
      case 'activities':
        await ref
            .read(selectedActivitiesProvider.notifier)
            .select(int.parse(entry.id), param: value);
        break;
    }
  }

  Future<void> _updateParam(_Entry entry, double value) async {
    switch (widget.type) {
      case 'diseases':
        await ref
            .read(selectedDiseasesProvider.notifier)
            .updateParam(entry.id, value);
        break;
      case 'traumas':
        await ref
            .read(selectedTraumasProvider.notifier)
            .updateParam(int.parse(entry.id), value);
        break;
      case 'activities':
        await ref
            .read(selectedActivitiesProvider.notifier)
            .updateParam(int.parse(entry.id), value);
        break;
    }
  }

  Future<void> _remove(_Entry entry) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Убрать запись?',
      message: '"${entry.name}" исчезнет из текущего состояния.',
      confirmLabel: 'Убрать',
    );
    if (!confirmed) return;
    switch (widget.type) {
      case 'diseases':
        await ref.read(selectedDiseasesProvider.notifier).deselect(entry.id);
        break;
      case 'traumas':
        await ref
            .read(selectedTraumasProvider.notifier)
            .deselect(int.parse(entry.id));
        break;
      case 'activities':
        await ref
            .read(selectedActivitiesProvider.notifier)
            .deselect(int.parse(entry.id));
        break;
    }
  }

  _TypeMeta _metaForType(String type) {
    switch (type) {
      case 'diseases':
        return const _TypeMeta(
          title: 'Болезни',
          subtitle: 'Диагнозы, которые влияют на HP',
          color: AppPalette.danger,
        );
      case 'traumas':
        return const _TypeMeta(
          title: 'Симптомы и травмы',
          subtitle: 'То, что беспокоит прямо сейчас',
          color: AppPalette.amber,
        );
      default:
        return const _TypeMeta(
          title: 'Активности',
          subtitle: 'Привычки, которые возвращают HP',
          color: AppPalette.mint,
        );
    }
  }
}

class _TypeMeta {
  final String title;
  final String subtitle;
  final Color color;

  const _TypeMeta({
    required this.title,
    required this.subtitle,
    required this.color,
  });
}

class _Entry {
  final String id;
  final String name;
  final bool selected;
  final double param;
  final EffectScale scale;
  final int effect;
  final String type;
  final bool fixed;

  const _Entry({
    required this.id,
    required this.name,
    required this.selected,
    required this.param,
    required this.scale,
    required this.effect,
    required this.type,
    this.fixed = false,
  });
}

class _EntryTile extends StatelessWidget {
  final _Entry entry;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  const _EntryTile({
    required this.entry,
    required this.color,
    required this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sign = entry.effect > 0 ? '+' : '';
    return GlassContainer(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: entry.selected
                  ? color.withValues(alpha: 0.18)
                  : theme.colorScheme.onSurface.withValues(alpha: 0.05),
            ),
            child: Icon(
              entry.selected ? Icons.check_rounded : Icons.add_rounded,
              size: 19,
              color: entry.selected
                  ? color
                  : theme.colorScheme.onSurface.withValues(alpha: 0.4),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
                if (entry.selected) ...[
                  const SizedBox(height: 3),
                  Text(
                    '${entry.scale.label}: ${entry.param.toInt()} · '
                    '$sign${entry.effect} HP',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onRemove != null)
            IconButton(
              onPressed: onRemove,
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: AppPalette.danger.withValues(alpha: 0.8),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                '$sign${entry.effect}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
