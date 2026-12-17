import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/config/ai_config.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/utils/dialogs.dart';
import 'package:project_hp/features/ai/domain/entities/ai_context.dart';
import 'package:project_hp/features/ai/domain/entities/ai_message.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/ai/domain/services/safety_service.dart';
import 'package:project_hp/features/ai/presentation/ai_chat_controller.dart';
import 'package:project_hp/features/ai/presentation/ai_providers.dart';
import 'package:project_hp/features/catalog/presentation/diseases_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_activities_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_traumas_provider.dart';
import 'package:project_hp/features/emergency/data/emergency_service.dart';
import 'package:project_hp/features/emergency/presentation/emergency_provider.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/medications/presentation/medications_provider.dart';

class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final _inputController = TextEditingController();
  final _inputFocus = FocusNode();
  final _scrollController = ScrollController();

  static const _greeting = 'Привет! Опиши, что ты делал или как себя чувствуешь. '
      'Я предложу добавить подходящие записи в дневник — '
      'но решение всегда за тобой.';

  @override
  void dispose() {
    _inputController.dispose();
    _inputFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputController.text).trim();
    if (text.isEmpty) return;
    final chat = ref.read(aiChatControllerProvider).valueOrNull;
    if (chat?.loading == true) return;
    final health = ref.read(healthStateProvider).valueOrNull;
    if (health == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала загрузи профиль здоровья')),
      );
      return;
    }

    _inputFocus.unfocus();
    _inputController.clear();
    await ref.read(aiChatControllerProvider.notifier).send(text);
    if (!mounted) return;
    _scrollToBottom();
  }

  Future<void> _cancel() async {
    await ref.read(aiChatControllerProvider.notifier).cancel();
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

  Future<void> _startNewDialog() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Начать новый диалог?',
      message: 'Предыдущая переписка сохранится в истории, но AI не будет '
          'её учитывать в новом диалоге.',
      confirmLabel: 'Новый диалог',
      danger: false,
    );
    if (!confirmed || !mounted) return;
    _inputController.clear();
    _inputFocus.unfocus();
    await ref.read(aiChatControllerProvider.notifier).startNewConversation();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Начат новый диалог')),
    );
  }

  Future<void> _applyMedicationMark(AiMedicationMark mark) async {
    final meds = ref.read(medicationsProvider).valueOrNull;
    final course = meds?.courseById(mark.courseId);
    if (meds == null || course == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Курс лекарства не найден')),
      );
      return;
    }
    final now = DateTime.now();
    final minutes = mark.minutes ?? _nearestMinutes(course.sortedTimes, now);
    if (minutes == null) return;
    try {
      await ref.read(medicationsProvider.notifier).toggleIntake(
            medicationId: mark.courseId,
            date: now,
            minutes: minutes,
            taken: true,
          );
      ref.read(aiChatControllerProvider.notifier).markApplied(mark.key);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Приём «${course.name}» отмечен в '
            '${AiMedicationCourse.timeLabel(minutes)}',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось отметить приём: $error')),
      );
    }
  }

  static int? _nearestMinutes(List<int> times, DateTime now) {
    if (times.isEmpty) return null;
    final nowMinutes = now.hour * 60 + now.minute;
    var best = times.first;
    var bestDiff = (best - nowMinutes).abs();
    for (final minutes in times.skip(1)) {
      final diff = (minutes - nowMinutes).abs();
      if (diff < bestDiff) {
        best = minutes;
        bestDiff = diff;
      }
    }
    return best;
  }

  Future<void> _apply(AiSuggestion suggestion) async {
    switch (suggestion.type) {
      case AiSuggestionType.activity:
        final id = int.tryParse(suggestion.id);
        if (id == null) return;
        await ref.read(selectedActivitiesProvider.notifier).select(
              id,
              param: suggestion.param,
            );
        break;
      case AiSuggestionType.trauma:
        final id = int.tryParse(suggestion.id);
        if (id == null) return;
        await ref.read(selectedTraumasProvider.notifier).select(
              id,
              param: suggestion.param,
            );
        break;
      case AiSuggestionType.disease:
        if (suggestion.id.isEmpty) return;
        await ref.read(selectedDiseasesProvider.notifier).select(
              suggestion.id,
              param: suggestion.param,
            );
        break;
    }
    ref.read(aiChatControllerProvider.notifier).markApplied(suggestion.id);
    if (!mounted) return;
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

  Future<void> _applyAll(List<AiSuggestion> suggestions, Set<String> applied) async {
    final pending = suggestions.where((s) => !applied.contains(s.id)).toList();
    for (final suggestion in pending) {
      await _apply(suggestion);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AiChatState>>(aiChatControllerProvider, (_, __) {
      _scrollToBottom();
    });

    final theme = Theme.of(context);
    final chatAsync = ref.watch(aiChatControllerProvider);
    final chat = chatAsync.valueOrNull ?? const AiChatState();
    final health = ref.watch(healthStateProvider).valueOrNull;
    final emergency = ref.watch(emergencySettingsProvider).valueOrNull;
    final configured = ref.watch(aiConfiguredProvider).valueOrNull;
    final hasEmergencySigns = chat.lastUserText != null &&
        SafetyService.hasEmergencySigns(chat.lastUserText!);
    final emergencyPhone = (emergency?.enabled ?? false) ? emergency!.phone : '';

    return Column(
      children: [
        GlassHeader(
          title: 'AI-ассистент',
          subtitle: 'Опиши день — я предложу записи',
          actions: [
            if (chat.messages.isNotEmpty)
              GlassIconButton(
                icon: Icons.add_comment_rounded,
                tooltip: 'Новый диалог',
                onTap: chat.loading ? null : _startNewDialog,
              ),
            GlassIconButton(
              icon: Icons.info_outline_rounded,
              onTap: () => _showInfo(context),
            ),
          ],
        ),
        if (hasEmergencySigns)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
            child: _EmergencyBanner(phone: emergencyPhone),
          ),
        Expanded(
          child: chatAsync.isLoading && !chatAsync.hasValue
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  controller: _scrollController,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                  children: [
                    if (configured == false) const _ConfigBanner(),
                    const _MessageBubble(
                      role: AiMessageRole.assistant,
                      text: _greeting,
                    ),
                    ...chat.messages.map(
                      (message) => _MessageBubble(
                        role: message.role,
                        text: message.text,
                      ),
                    ),
                    if (chat.loading)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 4),
                        child: Row(
                          children: [
                            const SizedBox(width: 4),
                            const _TypingDots(),
                            const SizedBox(width: 8),
                            Text(
                              chat.streamingText == null
                                  ? 'AI думает...'
                                  : 'AI формирует ответ...',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (chat.error != null)
                      _ErrorBanner(
                        message: chat.error!,
                        isLocal: chat.usedLocalFallback,
                        onRetry: chat.lastUserText == null
                            ? null
                            : () => ref
                                .read(aiChatControllerProvider.notifier)
                                .retryLast(),
                      ),
                    if (chat.suggestions.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            chat.usedLocalFallback
                                ? 'Найдено локально'
                                : 'Предложения',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Spacer(),
                          if (chat.suggestions.length > 1)
                            TextButton(
                              onPressed: () =>
                                  _applyAll(chat.suggestions, chat.applied),
                              child: const Text('Добавить всё'),
                            ),
                        ],
                      ),
                      ...chat.suggestions.map(
                        (suggestion) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _SuggestionCard(
                            suggestion: suggestion,
                            health: health,
                            applied: chat.applied.contains(suggestion.id),
                            onApply: () => _apply(suggestion),
                          ),
                        ),
                      ),
                    ],
                    if (chat.possibleDiseases.isNotEmpty) ...[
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
                      ...chat.possibleDiseases.map(
                        (suggestion) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _SuggestionCard(
                            suggestion: suggestion,
                            health: health,
                            applied: chat.applied.contains(suggestion.id),
                            onApply: () => _apply(suggestion),
                          ),
                        ),
                      ),
                    ],
                    if (chat.medicationMarks.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.medication_rounded,
                            size: 18,
                            color: AppPalette.pink,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Лекарства',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'AI не назначает лечение. Можно отметить уже '
                        'запланированный приём из вашего курса.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppPalette.amber,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...chat.medicationMarks.map(
                        (mark) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _MedicationMarkCard(
                            mark: mark,
                            applied: chat.applied.contains(mark.key),
                            onApply: () => _applyMedicationMark(mark),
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
                            onTap:
                                chat.loading ? null : () => _send(phrase),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
          child: Row(
            children: [
              for (final mode in AiResponseMode.values) ...[
                GlassChip(
                  label: mode.label,
                  selected: chat.mode == mode,
                  onTap: chat.loading
                      ? null
                      : () => ref
                          .read(aiChatControllerProvider.notifier)
                          .setMode(mode),
                ),
                if (mode != AiResponseMode.values.last) const SizedBox(width: 8),
              ],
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
                    onSubmitted: (_) {
                      if (!chat.loading) _send();
                    },
                  ),
                ),
                IconButton(
                  onPressed: chat.loading ? _cancel : () => _send(),
                  tooltip: chat.loading ? 'Остановить' : 'Отправить',
                  style: IconButton.styleFrom(
                    backgroundColor: chat.loading
                        ? AppPalette.danger
                        : theme.colorScheme.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(44, 44),
                  ),
                  icon: Icon(
                    chat.loading
                        ? Icons.stop_rounded
                        : Icons.arrow_upward_rounded,
                    size: 20,
                  ),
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
            'Я помню последние сообщения текущего диалога и могу задавать '
            'уточняющие вопросы о симптомах. Режимы «Кратко», «Подробно» и '
            '«Только записи» меняют формат ответа. Без сети локальные '
            'эвристики продолжают уточнять детали по справочнику. '
            'Кнопка «Новый диалог» начинает разговор с чистого листа.\n\n'
            'Ключ OpenCode Go лежит в ${AiConfig.secretsPath} '
            'или в защищённом хранилище устройства (настройки AI в профиле). '
            'Модель и endpoint — в lib/core/config/ai_config.dart. '
            'В production-сборке ключ не вшивается в APK: запросы идут '
            'через собственный AI-прокси.',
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

class _MessageBubble extends StatelessWidget {
  final AiMessageRole role;
  final String text;

  const _MessageBubble({required this.role, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = role == AiMessageRole.user;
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
          text,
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

class _MedicationMarkCard extends StatelessWidget {
  final AiMedicationMark mark;
  final bool applied;
  final VoidCallback onApply;

  const _MedicationMarkCard({
    required this.mark,
    required this.applied,
    required this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = mark.timeLabel;
    final details = [
      if (mark.dosage.trim().isNotEmpty) mark.dosage.trim(),
      ?time,
    ].join(' · ');
    return GlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(22),
      tint: AppPalette.pink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppPalette.pink.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.medication_rounded,
                  color: AppPalette.pink,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mark.courseName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      details.isEmpty
                          ? 'Приём из активного курса'
                          : 'Приём из курса · $details',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.5),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (mark.reason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              mark.reason,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 10),
          GlassButton(
            label: applied ? 'Отмечено' : 'Отметить приём',
            icon: applied ? Icons.check_rounded : Icons.done_rounded,
            secondary: applied,
            onTap: applied ? null : onApply,
          ),
        ],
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
    final effect = suggestion.hpEffect;
    final effectText =
        effect == null ? null : '${effect > 0 ? '+' : ''}$effect HP';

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
  const _ConfigBanner();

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
                'AI ещё не подключён. Укажи ключ OpenCode Go в '
                '${AiConfig.secretsPath} или в настройках AI в профиле. '
                'В production-сборке используется AI-прокси без ключа в APK. '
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
  final String? phone;

  const _EmergencyBanner({this.phone});

  bool get _hasPhone => phone != null && phone!.isNotEmpty;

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
            if (_hasPhone) ...[
              const SizedBox(height: 12),
              GlassButton(
                label: 'Позвонить',
                icon: Icons.phone_rounded,
                color: AppPalette.danger,
                onTap: () async {
                  await EmergencyService.makeEmergencyCall(phone ?? '');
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
  final VoidCallback? onRetry;

  const _ErrorBanner({
    required this.message,
    required this.isLocal,
    this.onRetry,
  });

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
            if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Ещё раз'),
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
