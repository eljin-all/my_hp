import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/config/ai_config.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/utils/dialogs.dart';
import 'package:project_hp/features/ai/domain/entities/ai_message.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/ai/domain/services/safety_service.dart';
import 'package:project_hp/features/ai/presentation/ai_apply_actions.dart';
import 'package:project_hp/features/ai/presentation/ai_chat_controller.dart';
import 'package:project_hp/features/ai/presentation/ai_providers.dart';
import 'package:project_hp/features/ai/presentation/widgets/ai_chat_widgets.dart';
import 'package:project_hp/features/emergency/presentation/emergency_provider.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';

class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final _inputController = TextEditingController();
  final _inputFocus = FocusNode();
  final _scrollController = ScrollController();

  static const _greeting =
      'Привет! Опиши, что ты делал или как себя чувствуешь. '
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
      message:
          'Предыдущая переписка сохранится в истории, но AI не будет '
          'её учитывать в новом диалоге.',
      confirmLabel: 'Новый диалог',
      danger: false,
    );
    if (!confirmed || !mounted) return;
    _inputController.clear();
    _inputFocus.unfocus();
    await ref.read(aiChatControllerProvider.notifier).startNewConversation();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Начат новый диалог')));
  }

  Future<void> _applyMedicationMark(AiMedicationMark mark) async {
    try {
      final message = await AiApplyActions.applyMedicationMark(ref, mark);
      if (!mounted || message == null) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось отметить приём: $error')),
      );
    }
  }

  Future<void> _apply(AiSuggestion suggestion) async {
    final message = await AiApplyActions.applySuggestion(ref, suggestion);
    if (!mounted || message == null) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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
    final hasEmergencySigns =
        chat.lastUserText != null &&
        SafetyService.hasEmergencySigns(chat.lastUserText!);
    final emergencyPhone = (emergency?.enabled ?? false)
        ? emergency!.phone
        : '';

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
            child: AiEmergencyBanner(phone: emergencyPhone),
          ),
        Expanded(
          child: chatAsync.isLoading && !chatAsync.hasValue
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  controller: _scrollController,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                  children: [
                    if (configured == false) const AiConfigBanner(),
                    const AiMessageBubble(
                      role: AiMessageRole.assistant,
                      text: _greeting,
                    ),
                    ...chat.messages.map(
                      (message) => AiMessageBubble(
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
                            const AiTypingDots(),
                            const SizedBox(width: 8),
                            Text(
                              chat.streamingText == null
                                  ? 'AI думает...'
                                  : 'AI формирует ответ...',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (chat.error != null)
                      AiErrorBanner(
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
                              onPressed: () => AiApplyActions.applyAll(
                                ref,
                                chat.suggestions,
                                chat.applied,
                              ),
                              child: const Text('Добавить всё'),
                            ),
                        ],
                      ),
                      ...chat.suggestions.map(
                        (suggestion) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AiSuggestionCard(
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
                          child: AiSuggestionCard(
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
                          child: AiMedicationMarkCard(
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
                            onTap: chat.loading ? null : () => _send(phrase),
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
                if (mode != AiResponseMode.values.last)
                  const SizedBox(width: 8),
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
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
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
                    foregroundColor: chat.loading
                        ? Colors.white
                        : theme.colorScheme.onPrimary,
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
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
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
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 16),
          GlassButton(label: 'Понятно', onTap: () => Navigator.pop(context)),
        ],
      ),
    );
  }
}
