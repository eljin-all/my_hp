import 'package:flutter/material.dart';

import 'package:project_hp/core/config/ai_config.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/ai/domain/entities/ai_message.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/emergency/data/emergency_service.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';

class AiMessageBubble extends StatelessWidget {
  final AiMessageRole role;
  final String text;

  const AiMessageBubble({super.key, required this.role, required this.text});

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
                    Color.lerp(
                          theme.colorScheme.primary,
                          AppPalette.pink,
                          0.3,
                        ) ??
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

class AiMedicationMarkCard extends StatelessWidget {
  final AiMedicationMark mark;
  final bool applied;
  final VoidCallback onApply;

  const AiMedicationMarkCard({
    super.key,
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
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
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

class AiSuggestionCard extends StatelessWidget {
  final AiSuggestion suggestion;
  final HealthState? health;
  final bool applied;
  final VoidCallback onApply;

  const AiSuggestionCard({
    super.key,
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
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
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

class AiConfigBanner extends StatelessWidget {
  const AiConfigBanner({super.key});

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

class AiEmergencyBanner extends StatelessWidget {
  final String? phone;

  const AiEmergencyBanner({super.key, this.phone});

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
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AppPalette.danger,
                  size: 22,
                ),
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

class AiErrorBanner extends StatelessWidget {
  final String message;
  final bool isLocal;
  final VoidCallback? onRetry;

  const AiErrorBanner({
    super.key,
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
              isLocal
                  ? Icons.offline_bolt_rounded
                  : Icons.error_outline_rounded,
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

class AiTypingDots extends StatefulWidget {
  const AiTypingDots({super.key});

  @override
  State<AiTypingDots> createState() => _AiTypingDotsState();
}

class _AiTypingDotsState extends State<AiTypingDots>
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
                (0.3 + 0.7 * (((_controller.value + index / 3) % 1.0))).clamp(
                  0.0,
                  1.0,
                );
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: opacity),
              ),
            );
          }),
        );
      },
    );
  }
}
