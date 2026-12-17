import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/ai_config.dart';
import '../models/ai_models.dart';
import '../providers/diary_provider.dart';
import '../providers/diseases_provider.dart';
import '../providers/emergency_provider.dart';
import '../providers/health_state_provider.dart';
import '../providers/selected_activities_provider.dart';
import '../providers/selected_traumas_provider.dart';
import '../services/ai_service.dart';
import '../services/emergency_service.dart';
import '../services/hp_service.dart';
import '../services/safety_service.dart';
import '../state/health_state.dart';
import '../theme/app_theme.dart';
import '../widgets/glass.dart';

class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final _inputController = TextEditingController();
  final _inputFocus = FocusNode();
  final _scrollController = ScrollController();
  final _service = AiService();

  final List<_ChatMessage> _messages = [
    const _ChatMessage(
      role: _ChatRole.assistant,
      text: 'Привет! Опиши, что ты делал или как себя чувствуешь. '
          'Я предложу добавить подходящие записи в дневник — '
          'но решение всегда за тобой.',
    ),
  ];

  List<AiSuggestion> _suggestions = [];
  List<AiSuggestion> _possibleDiseases = [];
  final Set<String> _applied = {};
  bool _loading = false;
  String? _error;
  String? _lastUserText;
  bool _usedLocalFallback = false;

  @override
  void dispose() {
    _inputController.dispose();
    _inputFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputController.text).trim();
    if (text.isEmpty || _loading) return;
    _inputFocus.unfocus();
    final health = ref.read(healthStateProvider).valueOrNull;
    if (health == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала загрузи профиль здоровья')),
      );
      return;
    }

    setState(() {
      _messages.add(_ChatMessage(role: _ChatRole.user, text: text));
      _loading = true;
      _error = null;
      _suggestions = [];
      _possibleDiseases = [];
      _applied.clear();
      _lastUserText = text;
      _usedLocalFallback = false;
    });
    _inputController.clear();
    _scrollToBottom();

    try {
      final result = await _service.suggest(
        text: text,
        health: health,
        diary: ref.read(diaryProvider).valueOrNull ?? [],
      );
      if (!mounted) return;
      setState(() {
        _messages.add(
          _ChatMessage(role: _ChatRole.assistant, text: result.reply),
        );
        _suggestions = result.suggestions;
        _possibleDiseases = result.possibleDiseases;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      final fallback = _service.localResult(text: text, health: health);
      setState(() {
        _error = error.toString();
        _suggestions = fallback.suggestions;
        _possibleDiseases = [];
        _usedLocalFallback = true;
        _messages.add(
          _ChatMessage(role: _ChatRole.assistant, text: fallback.reply),
        );
        _loading = false;
      });
    }
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 180,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _apply(AiSuggestion suggestion) async {
    switch (suggestion.type) {
      case AiSuggestionType.activity:
        await ref.read(selectedActivitiesProvider.notifier).select(
              int.parse(suggestion.id),
              param: suggestion.param,
            );
        break;
      case AiSuggestionType.trauma:
        await ref.read(selectedTraumasProvider.notifier).select(
              int.parse(suggestion.id),
              param: suggestion.param,
            );
        break;
      case AiSuggestionType.disease:
        await ref.read(selectedDiseasesProvider.notifier).select(
              suggestion.id,
              param: suggestion.param,
            );
        break;
    }
    if (!mounted) return;
    setState(() => _applied.add(suggestion.id));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          suggestion.isPossible
              ? '«${suggestion.name}» добавлено как возможная болезнь — проверь у врача'
              : '«${suggestion.name}» добавлено',
        ),
      ),
    );
  }

  Future<void> _applyAll() async {
    final pending = _suggestions
        .where((s) => !_applied.contains(s.id))
        .toList();
    for (final suggestion in pending) {
      await _apply(suggestion);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final health = ref.watch(healthStateProvider).valueOrNull;
    final emergency = ref.watch(emergencySettingsProvider).valueOrNull;
    final hasEmergencySigns = _lastUserText != null &&
        SafetyService.hasEmergencySigns(_lastUserText!);

    return Column(
      children: [
        GlassHeader(
          title: 'AI-ассистент',
          subtitle: 'Опиши день — я предложу записи',
          actions: [
            GlassIconButton(
              icon: Icons.info_outline_rounded,
              onTap: () => _showInfo(context),
            ),
          ],
        ),
        if (hasEmergencySigns)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
            child: _EmergencyBanner(
              hasPhone: emergency?.enabled == true &&
                  (emergency?.phone.isNotEmpty ?? false),
            ),
          ),
        Expanded(
          child: ListView(
            controller: _scrollController,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
            children: [
              if (!AiConfig.isConfigured) _ConfigBanner(),
              ..._messages.map((message) => _MessageBubble(message: message)),
              if (_loading)
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 4),
                  child: Row(
                    children: [
                      const SizedBox(width: 4),
                      _TypingDots(),
                      const SizedBox(width: 8),
                      Text(
                        'AI думает...',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.45),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_error != null)
                _ErrorBanner(
                  message: _error!,
                  isLocal: _usedLocalFallback,
                ),
              if (_suggestions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      _usedLocalFallback ? 'Найдено локально' : 'Предложения',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    if (_suggestions.length > 1)
                      TextButton(
                        onPressed: _applyAll,
                        child: const Text('Добавить всё'),
                      ),
                  ],
                ),
                ..._suggestions.map(
                  (suggestion) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _SuggestionCard(
                      suggestion: suggestion,
                      health: health,
                      applied: _applied.contains(suggestion.id),
                      onApply: () => _apply(suggestion),
                    ),
                  ),
                ),
              ],
              if (_possibleDiseases.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(
                      Icons.psychology_alt_rounded,
                      size: 18,
                      color: AppPalette.amber,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Возможные болезни',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Это предположения AI по симптомам, а не диагноз. '
                  'Не добавляй болезнь в дневник без подтверждения врача.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppPalette.amber,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                ..._possibleDiseases.map(
                  (suggestion) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _SuggestionCard(
                      suggestion: suggestion,
                      health: health,
                      applied: _applied.contains(suggestion.id),
                      onApply: () => _apply(suggestion),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final phrase in const [
                    'Пробежал 5 км',
                    'Плохо спал',
                    'Болит голова',
                    'Много воды',
                  ])
                    GlassChip(
                      label: phrase,
                      onTap: _loading ? null : () => _send(phrase),
                    ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 98),
          child: GlassContainer(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
            borderRadius: BorderRadius.circular(24),
            strong: true,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputController,
                    focusNode: _inputFocus,
                    textCapitalization: TextCapitalization.sentences,
                    minLines: 1,
                    maxLines: 4,
                    onTapOutside: (_) => _inputFocus.unfocus(),
                    decoration: const InputDecoration(
                      hintText: 'Что было сегодня?',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                IconButton(
                  onPressed: _loading ? null : () => _send(),
                  style: IconButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(44, 44),
                  ),
                  icon: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.arrow_upward_rounded, size: 20),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showInfo(BuildContext context) {
    showGlassSheet(
      context,
      builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GlassHandle(),
          Text(
            'Как работает AI',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 12),
          Text(
            'Я не ставлю диагнозы и не назначаю лечение. '
            'Я только нахожу подходящие записи в твоём справочнике '
            'и предлагаю их. Добавляешь ты сам.\n\n'
            'Ключ OpenCode Go лежит в lib/config/ai_secrets.dart. '
            'Модель и endpoint — в lib/config/ai_config.dart.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  height: 1.45,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.7),
                ),
          ),
          const SizedBox(height: 16),
          GlassButton(
            label: 'Понятно',
            onTap: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

enum _ChatRole { user, assistant }

class _ChatMessage {
  final _ChatRole role;
  final String text;

  const _ChatMessage({required this.role, required this.text});
}

class _MessageBubble extends StatelessWidget {
  final _ChatMessage message;

  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.role == _ChatRole.user;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: isUser
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    theme.colorScheme.primary,
                    Color.lerp(theme.colorScheme.primary, AppPalette.pink, 0.3) ??
                        theme.colorScheme.primary,
                  ],
                )
              : null,
          color: isUser
              ? null
              : Colors.white.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.08 : 0.5,
                ),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(isUser ? 20 : 6),
            bottomRight: Radius.circular(isUser ? 6 : 20),
          ),
          border: isUser
              ? null
              : Border.all(
                  color: Colors.white.withValues(
                    alpha: theme.brightness == Brightness.dark ? 0.1 : 0.7,
                  ),
                ),
        ),
        child: Text(
          message.text,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isUser ? Colors.white : theme.colorScheme.onSurface,
            height: 1.4,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  final AiSuggestion suggestion;
  final HealthState? health;
  final bool applied;
  final VoidCallback onApply;

  const _SuggestionCard({
    required this.suggestion,
    required this.health,
    required this.applied,
    required this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = _meta(suggestion.type);
    final alreadySelected = _isSelected();
    final effect = _effect();
    final effectText = effect == null
        ? null
        : '${effect > 0 ? '+' : ''}$effect HP';

    return GlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(22),
      tint: meta.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: meta.color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(meta.icon, color: meta.color, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      suggestion.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      suggestion.isPossible
                          ? 'Возможная болезнь · ${suggestion.paramLabel}'
                          : '${suggestion.typeLabel} · ${suggestion.paramLabel}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.5),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (effectText != null)
                GlassPill(
                  label: effectText,
                  color: (effect ?? 0) >= 0
                      ? AppPalette.mint
                      : AppPalette.danger,
                ),
            ],
          ),
          if (suggestion.reason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              suggestion.reason,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                height: 1.35,
              ),
            ),
          ],
          if (suggestion.type == AiSuggestionType.disease) ...[
            const SizedBox(height: 8),
            Text(
              suggestion.isPossible
                  ? 'Предположение по симптомам — это не диагноз. Проверь у врача.'
                  : 'Проверь, что это действительно твой диагноз',
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppPalette.amber,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '${(suggestion.confidence * 100).round()}% уверенность',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                ),
              ),
              const Spacer(),
              if (applied || alreadySelected)
                GlassPill(
                  label: applied ? 'Добавлено' : 'Уже в дневнике',
                  icon: Icons.check_rounded,
                  color: AppPalette.mint,
                )
              else
                GlassButton(
                  label: 'Добавить',
                  icon: Icons.add_rounded,
                  onTap: onApply,
                ),
            ],
          ),
        ],
      ),
    );
  }

  bool _isSelected() {
    final state = health;
    if (state == null) return false;
    switch (suggestion.type) {
      case AiSuggestionType.activity:
        return state.selectedActivityIds.contains(int.tryParse(suggestion.id));
      case AiSuggestionType.trauma:
        return state.selectedTraumaIds.contains(int.tryParse(suggestion.id));
      case AiSuggestionType.disease:
        return state.selectedDiseaseIds.contains(suggestion.id);
    }
  }

  int? _effect() {
    final state = health;
    if (state == null) return null;
    switch (suggestion.type) {
      case AiSuggestionType.activity:
        final id = int.tryParse(suggestion.id);
        final activity =
            state.allActivities.where((e) => e['id'] == id).firstOrNull;
        if (activity == null) return null;
        return HpService.calculateActivityEffect(activity, suggestion.param)
            .round();
      case AiSuggestionType.trauma:
        final id = int.tryParse(suggestion.id);
        final trauma =
            state.allTraumas.where((e) => e['id'] == id).firstOrNull;
        if (trauma == null) return null;
        return -HpService.calculateTraumaEffect(trauma, suggestion.param)
            .round();
      case AiSuggestionType.disease:
        final disease =
            state.allDiseases.where((e) => e.id == suggestion.id).firstOrNull;
        if (disease == null) return null;
        return -HpService.calculateDiseaseEffect(disease, suggestion.param)
            .round();
    }
  }

  _SuggestionMeta _meta(AiSuggestionType type) {
    switch (type) {
      case AiSuggestionType.activity:
        return const _SuggestionMeta(
          icon: Icons.directions_run_rounded,
          color: AppPalette.mint,
        );
      case AiSuggestionType.trauma:
        return const _SuggestionMeta(
          icon: Icons.healing_rounded,
          color: AppPalette.amber,
        );
      case AiSuggestionType.disease:
        return const _SuggestionMeta(
          icon: Icons.medical_information_rounded,
          color: AppPalette.danger,
        );
    }
  }
}

class _SuggestionMeta {
  final IconData icon;
  final Color color;

  const _SuggestionMeta({required this.icon, required this.color});
}

class _ConfigBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassContainer(
        padding: const EdgeInsets.all(16),
        tint: AppPalette.amber,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.key_rounded, color: AppPalette.amber, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'AI ещё не подключён. Вставь ключ OpenCode Go в '
                'lib/config/ai_secrets.dart и сделай hot restart. '
                'Пока работает локальный поиск по справочнику.',
                style: theme.textTheme.bodySmall?.copyWith(
                  height: 1.4,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmergencyBanner extends StatelessWidget {
  final bool hasPhone;

  const _EmergencyBanner({required this.hasPhone});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassContainer(
        padding: const EdgeInsets.all(16),
        tint: AppPalette.danger,
        strong: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: AppPalette.danger, size: 22),
                const SizedBox(width: 8),
                Text(
                  'Возможно, нужна срочная помощь',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Если состояние резко ухудшилось, не полагайся на приложение. '
              'Позвони в скорую или обратись к врачу.',
              style: theme.textTheme.bodySmall?.copyWith(
                height: 1.4,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            if (hasPhone) ...[
              const SizedBox(height: 12),
              GlassButton(
                label: 'Позвонить',
                icon: Icons.phone_rounded,
                color: AppPalette.danger,
                onTap: () async {
                  await EmergencyService.makeEmergencyCall();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final bool isLocal;

  const _ErrorBanner({required this.message, required this.isLocal});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: GlassContainer(
        padding: const EdgeInsets.all(13),
        tint: isLocal ? AppPalette.amber : AppPalette.danger,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isLocal ? Icons.offline_bolt_rounded : Icons.error_outline_rounded,
              size: 18,
              color: isLocal ? AppPalette.amber : AppPalette.danger,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isLocal
                    ? 'AI недоступен. Ниже — локальные совпадения по справочнику.'
                    : message,
                style: theme.textTheme.labelSmall?.copyWith(
                  height: 1.4,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (index) {
            final opacity =
                (0.3 + 0.7 * (((_controller.value + index / 3) % 1.0)))
                    .clamp(0.0, 1.0);
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: opacity),
              ),
            );
          }),
        );
      },
    );
  }
}
