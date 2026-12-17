import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/profile/presentation/user_provider.dart';
import 'package:project_hp/features/references/domain/entities/reference_entities.dart';

class _SectionMeta {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String detailsLabel;
  final String disclaimer;

  const _SectionMeta({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.detailsLabel,
    required this.disclaimer,
  });
}

_SectionMeta _metaFor(ReferenceSection? section) {
  switch (section) {
    case null:
      return const _SectionMeta(
        title: 'Продукты и вода',
        subtitle: 'Калории и БЖУ на 100 г, ориентир по воде',
        icon: Icons.restaurant_rounded,
        color: AppPalette.mint,
        detailsLabel: 'Примечание',
        disclaimer: 'Данные ориентировочные и зависят от продукта и способа '
            'приготовления. Это не персональная диета.',
      );
    case ReferenceSection.habits:
      return const _SectionMeta(
        title: 'Привычки',
        subtitle: 'Простые ежедневные привычки',
        icon: Icons.check_circle_outline_rounded,
        color: AppPalette.amber,
        detailsLabel: 'Как внедрить',
        disclaimer: 'Выбирайте то, что подходит именно вам, без давления и '
            'строгих запретов.',
      );
    case ReferenceSection.skin:
      return const _SectionMeta(
        title: 'Кожа',
        subtitle: 'Частые состояния кожи',
        icon: Icons.spa_rounded,
        color: AppPalette.pink,
        detailsLabel: 'На что обратить внимание',
        disclaimer: 'Справочная информация не заменяет осмотр дерматолога. '
            'Диагноз и лечение обсуждайте с врачом.',
      );
    case ReferenceSection.dental:
      return const _SectionMeta(
        title: 'Стоматология',
        subtitle: 'Зубы, дёсны и профилактика',
        icon: Icons.medical_services_rounded,
        color: AppPalette.primary,
        detailsLabel: 'На что обратить внимание',
        disclaimer: 'Справочная информация не заменяет осмотр стоматолога.',
      );
    case ReferenceSection.labs:
      return const _SectionMeta(
        title: 'Анализы',
        subtitle: 'Что показывает и как готовиться',
        icon: Icons.science_rounded,
        color: AppPalette.primary,
        detailsLabel: 'Подготовка',
        disclaimer: 'Нормы зависят от лаборатории, пола и возраста. '
            'Результаты интерпретирует врач.',
      );
    case ReferenceSection.vaccinations:
      return const _SectionMeta(
        title: 'Вакцинации',
        subtitle: 'Основные прививки',
        icon: Icons.health_and_safety_rounded,
        color: AppPalette.mint,
        detailsLabel: 'Когда и кому',
        disclaimer: 'План вакцинации индивидуален — уточняйте у врача.',
      );
    case ReferenceSection.doctorVisits:
      return const _SectionMeta(
        title: 'Приёмы врача',
        subtitle: 'К каким специалистам и как часто',
        icon: Icons.local_hospital_rounded,
        color: AppPalette.danger,
        detailsLabel: 'Как часто',
        disclaimer: 'Частота осмотров зависит от возраста и факторов риска. '
            'При острых жалобах не откладывайте визит к врачу.',
      );
  }
}

class ReferenceHubScreen extends StatelessWidget {
  const ReferenceHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sections = <ReferenceSection?>[
      null,
      ReferenceSection.habits,
      ReferenceSection.skin,
      ReferenceSection.dental,
      ReferenceSection.labs,
      ReferenceSection.vaccinations,
      ReferenceSection.doctorVisits,
    ];
    return GlassScaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: GlassHeader(
              title: 'Справочники',
              subtitle: 'Базы знаний на устройстве',
              onBack: () => Navigator.pop(context),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 60),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final section in sections)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _HubCard(
                        meta: _metaFor(section),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ReferenceListScreen(
                              section: section,
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Справочники входят в предсобранную локальную базу '
                    'catalog.db и работают без интернета.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      height: 1.4,
                      color: theme.colorScheme.onSurface
                          .withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HubCard extends StatelessWidget {
  final _SectionMeta meta;
  final VoidCallback onTap;

  const _HubCard({required this.meta, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(15),
      borderRadius: BorderRadius.circular(22),
      tint: meta.color,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: meta.color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(meta.icon, color: meta.color, size: 23),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meta.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta.subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
          ),
        ],
      ),
    );
  }
}

class ReferenceListScreen extends ConsumerStatefulWidget {
  final ReferenceSection? section;

  const ReferenceListScreen({super.key, this.section});

  @override
  ConsumerState<ReferenceListScreen> createState() =>
      _ReferenceListScreenState();
}

class _ReferenceListScreenState extends ConsumerState<ReferenceListScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';
  Future<List<FoodItem>>? _foodsFuture;
  Future<List<ReferenceEntry>>? _entriesFuture;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _load() {
    final repo = ref.read(catalogRepositoryProvider);
    final requestId = ++_requestId;
    final query = _query;
    if (widget.section == null) {
      final future = repo.getFoods(query: query);
      _foodsFuture = future;
      future.then((_) {
        if (mounted && requestId == _requestId) setState(() {});
      });
    } else {
      final future = repo.getReferenceEntries(widget.section!, query: query);
      _entriesFuture = future;
      future.then((_) {
        if (mounted && requestId == _requestId) setState(() {});
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      _query = value;
      setState(_load);
    });
  }

  @override
  Widget build(BuildContext context) {
    final meta = _metaFor(widget.section);
    return GlassScaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: GlassHeader(
              title: meta.title,
              subtitle: meta.subtitle,
              onBack: () => Navigator.pop(context),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Поиск по названию или категории...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _debounce?.cancel();
                            _searchController.clear();
                            setState(() {
                              _query = '';
                              _load();
                            });
                          },
                        )
                      : null,
                ),
                onChanged: _onSearchChanged,
              ),
            ),
          ),
          if (widget.section == null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                child: _HydrationCard(),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 70),
              child: widget.section == null
                  ? _buildFoods(meta)
                  : _buildEntries(meta),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFoods(_SectionMeta meta) {
    final future = _foodsFuture;
    if (future == null) return const SizedBox.shrink();
    return FutureBuilder<List<FoodItem>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return GlassContainer(
            child: Text('Не удалось загрузить справочник: ${snapshot.error}'),
          );
        }
        final items = snapshot.data ?? const <FoodItem>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (items.isEmpty)
              const _EmptyReference()
            else
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _FoodCard(item: item),
                ),
            const SizedBox(height: 8),
            _Disclaimer(text: meta.disclaimer),
          ],
        );
      },
    );
  }

  Widget _buildEntries(_SectionMeta meta) {
    final future = _entriesFuture;
    if (future == null) return const SizedBox.shrink();
    return FutureBuilder<List<ReferenceEntry>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return GlassContainer(
            child: Text('Не удалось загрузить справочник: ${snapshot.error}'),
          );
        }
        final items = snapshot.data ?? const <ReferenceEntry>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (items.isEmpty)
              const _EmptyReference()
            else
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ReferenceCard(item: item, meta: meta),
                ),
            const SizedBox(height: 8),
            _Disclaimer(text: meta.disclaimer),
          ],
        );
      },
    );
  }
}

class _HydrationCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final user = ref.watch(userNotifierProvider).valueOrNull;
    final liters = user == null
        ? null
        : (user.weight * 30 / 1000).toStringAsFixed(1).replaceAll('.', ',');
    return GlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(20),
      tint: AppPalette.primary,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppPalette.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.water_drop_rounded,
              size: 19,
              color: AppPalette.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  liters == null
                      ? 'Ориентир по воде: 30 мл на кг веса в день'
                      : 'Ориентир по воде: около $liters л в день',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Расчёт по весу из профиля. Потребность зависит от '
                  'активности, погоды и состояния здоровья.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    height: 1.35,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.58),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FoodCard extends StatelessWidget {
  final FoodItem item;

  const _FoodCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final note = item.note.trim();
    return GlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GlassPill(
                label: item.category,
                color: AppPalette.mint,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _MacroChip(label: '${_fmt(item.kcal)} ккал', color: AppPalette.amber),
              _MacroChip(label: 'Б ${_fmt(item.protein)} г', color: AppPalette.mint),
              _MacroChip(label: 'Ж ${_fmt(item.fat)} г', color: AppPalette.pink),
              _MacroChip(label: 'У ${_fmt(item.carbs)} г', color: AppPalette.primary),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'На 100 г продукта',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.42),
            ),
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              note,
              style: theme.textTheme.labelSmall?.copyWith(
                height: 1.35,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.58),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _fmt(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(1).replaceAll('.', ',');
  }
}

class _MacroChip extends StatelessWidget {
  final String label;
  final Color color;

  const _MacroChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
        ),
      ),
    );
  }
}

class _ReferenceCard extends StatelessWidget {
  final ReferenceEntry item;
  final _SectionMeta meta;

  const _ReferenceCard({required this.item, required this.meta});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = item.details.trim();
    final note = item.note.trim();
    return GlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GlassPill(label: item.category, color: meta.color),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            item.description,
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.4,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.66),
            ),
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: meta.color.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${meta.detailsLabel}: $details',
                style: theme.textTheme.labelSmall?.copyWith(
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                ),
              ),
            ),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              note,
              style: theme.textTheme.labelSmall?.copyWith(
                height: 1.35,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyReference extends StatelessWidget {
  const _EmptyReference();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Icon(
            Icons.search_off_rounded,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Ничего не найдено. Попробуйте изменить запрос.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.58),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  final String text;

  const _Disclaimer({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.labelSmall?.copyWith(
        height: 1.4,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.48),
      ),
    );
  }
}
