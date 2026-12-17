import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../data/systems.dart';
import '../models/disease.dart';
import '../providers/diseases_provider.dart';
import '../providers/health_state_provider.dart';
import '../services/hp_service.dart';
import '../state/health_state.dart';
import '../state/model_state.dart';
import '../theme/app_theme.dart';
import '../utils/dialogs.dart';
import '../utils/search_cache.dart';
import '../widgets/glass.dart';

class SystemViewScreen extends ConsumerStatefulWidget {
  final SystemInfo item;

  const SystemViewScreen({super.key, required this.item});

  @override
  ConsumerState<SystemViewScreen> createState() => _SystemViewScreenState();
}

class _SystemViewScreenState extends ConsumerState<SystemViewScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _searchQuery = '';
  List<Disease>? _cachedDiseases;
  List<Disease>? _cachedSource;
  String _cachedQuery = '';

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

  List<Disease> _filterDiseases(HealthState? health, String query) {
    final all = health?.allDiseases ?? const <Disease>[];
    if (identical(all, _cachedSource) &&
        query == _cachedQuery &&
        _cachedDiseases != null) {
      return _cachedDiseases!;
    }
    final systemId = widget.item.id.trim();
    final result = <Disease>[];
    for (final disease in all) {
      if (disease.system.trim() != systemId) continue;
      if (query.isNotEmpty &&
          !lowerCached(disease.name).contains(query) &&
          !lowerCached(disease.id).contains(query)) {
        continue;
      }
      result.add(disease);
    }
    _cachedSource = all;
    _cachedQuery = query;
    _cachedDiseases = result;
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final health = ref.watch(healthStateProvider).valueOrNull;
    final selected =
        ref.watch(selectedDiseasesProvider).valueOrNull ?? const <String>[];
    final theme = Theme.of(context);

    final query = _searchQuery.trim().toLowerCase();
    final diseases = _filterDiseases(health, query);

    final percent = health?.systemPercent(widget.item.id) ?? 1.0;
    final modelState = HpService.modelStateForPercent(percent);
    final statusColor = _statusColor(percent);
    final statusLabel = _statusLabel(percent);

    return GlassScaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: GlassHeader(
              title: widget.item.name,
              subtitle: widget.item.subtitle,
              onBack: () => Navigator.pop(context),
              actions: [
                GlassPill(
                  label: statusLabel,
                  color: statusColor,
                  filled: true,
                  icon: Icons.circle,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: GlassContainer(
                padding: EdgeInsets.zero,
                borderRadius: BorderRadius.circular(30),
                child: SizedBox(
                  height: 330,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(30),
                          child: ModelViewer(
                            key: ValueKey('${widget.item.id}-$modelState'),
                            src: widget.item.modelPath,
                            variantName: _variantName(modelState),
                            autoRotate: true,
                            cameraControls: true,
                            interactionPrompt: InteractionPrompt.none,
                            backgroundColor: Colors.transparent,
                            exposure: 1.05,
                            cameraOrbit: '-20deg 75deg 2.6m',
                          ),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 12,
                        child: Center(
                          child: GlassPill(
                            label: '${(percent * 100).round()}% ресурса · '
                                '${modelState == ModelState.good ? 'норма' : modelState == ModelState.mid ? 'внимание' : 'риск'}',
                            icon: Icons.view_in_ar_rounded,
                            color: statusColor,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Поиск по системе...',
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
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
              child: Row(
                children: [
                  Text(
                    'Записи системы',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${diseases.length}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (diseases.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: GlassContainer(
                  child: Text(
                    'Ничего не нашлось',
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
                itemCount: diseases.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final disease = diseases[index];
                  return _DiseaseTile(
                    disease: disease,
                    selected: selected.contains(disease.id),
                    param: health?.diseaseParams[disease.id] ?? 1,
                    onTap: () => _toggle(disease, selected.contains(disease.id)),
                    onRemove: () => _remove(disease),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _toggle(Disease disease, bool selected) async {
    if (selected) {
      final health = ref.read(healthStateProvider).valueOrNull;
      final scale = HpService.diseaseScale(disease);
      final value = await showEffectParamSheet(
        context,
        title: disease.name,
        subtitle: 'Изменить параметр записи',
        scale: scale,
        initialValue: health?.diseaseParams[disease.id] ?? 1,
      );
      if (value != null) {
        await ref
            .read(selectedDiseasesProvider.notifier)
            .updateParam(disease.id, value);
      }
      return;
    }

    final scale = HpService.diseaseScale(disease);
    final value = await showEffectParamSheet(
      context,
      title: disease.name,
      subtitle: 'Насколько это влияет на состояние?',
      scale: scale,
    );
    if (value == null) return;
    await ref
        .read(selectedDiseasesProvider.notifier)
        .select(disease.id, param: value);
  }

  Future<void> _remove(Disease disease) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Убрать болезнь?',
      message: '"${disease.name}" исчезнет из текущего состояния.',
      confirmLabel: 'Убрать',
    );
    if (!confirmed) return;
    await ref.read(selectedDiseasesProvider.notifier).deselect(disease.id);
  }

  String _variantName(ModelState state) {
    switch (state) {
      case ModelState.good:
        return 'good';
      case ModelState.mid:
        return 'mid';
      case ModelState.bad:
        return 'bad';
    }
  }

  String _statusLabel(double percent) {
    if (percent > 0.7) return 'В норме';
    if (percent > 0.4) return 'Внимание';
    return 'Риск';
  }

  Color _statusColor(double percent) {
    if (percent > 0.7) return AppPalette.mint;
    if (percent > 0.4) return AppPalette.amber;
    return AppPalette.danger;
  }
}

class _DiseaseTile extends StatelessWidget {
  final Disease disease;
  final bool selected;
  final double param;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _DiseaseTile({
    required this.disease,
    required this.selected,
    required this.param,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effect = HpService.calculateDiseaseEffect(disease, param).round();
    final scale = HpService.diseaseScale(disease);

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
              color: selected
                  ? AppPalette.mint.withValues(alpha: 0.18)
                  : theme.colorScheme.onSurface.withValues(alpha: 0.05),
            ),
            child: Icon(
              selected ? Icons.check_rounded : Icons.add_rounded,
              size: 19,
              color: selected
                  ? AppPalette.mint
                  : theme.colorScheme.onSurface.withValues(alpha: 0.45),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  disease.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
                if (selected) ...[
                  const SizedBox(height: 3),
                  Text(
                    '${scale.label}: ${param.toInt()} · −$effect HP',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (selected)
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
                '−${disease.hp}',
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
