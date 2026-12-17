import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/ai/presentation/ai_providers.dart';
import 'package:project_hp/features/catalog/presentation/diseases_provider.dart';
import 'package:project_hp/features/diagnosis_scan/domain/entities/diagnosis_analysis.dart';
import 'package:project_hp/features/diagnosis_scan/presentation/diagnosis_scan_providers.dart';
import 'package:project_hp/features/profile/presentation/user_provider.dart';

class DiagnosisScanScreen extends ConsumerStatefulWidget {
  const DiagnosisScanScreen({super.key});

  @override
  ConsumerState<DiagnosisScanScreen> createState() =>
      _DiagnosisScanScreenState();
}

class _DiagnosisScanScreenState extends ConsumerState<DiagnosisScanScreen> {
  final _textController = TextEditingController();
  final _textFocus = FocusNode();
  bool _hasText = false;
  bool _ocrBusy = false;
  bool _analysisBusy = false;
  DiagnosisAnalysis? _analysis;
  String? _ocrError;
  String? _analysisError;
  final Set<String> _adding = <String>{};
  int _opId = 0;

  @override
  void dispose() {
    _textController.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  Future<void> _pickAndRecognize(ImageSource source) async {
    if (_ocrBusy || _analysisBusy) return;
    final op = ++_opId;
    XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2600,
        imageQuality: 95,
      );
    } catch (error) {
      if (!mounted || op != _opId) return;
      setState(() {
        _ocrError = 'Не удалось открыть '
            '${source == ImageSource.camera ? 'камеру' : 'галерею'}: '
            '${_shortError(error)}';
      });
      return;
    }
    if (file == null) return;
    final path = file.path;
    if (!mounted || op != _opId) {
      await _deleteQuietly(path);
      return;
    }
    final ocr = ref.read(ocrServiceProvider);
    setState(() {
      _ocrBusy = true;
      _ocrError = null;
      _analysisError = null;
      _analysis = null;
    });
    try {
      final text = await ocr.recognizeImage(path);
      if (!mounted || op != _opId) return;
      setState(() {
        _ocrBusy = false;
        _hasText = true;
        _textController.text = text;
        _analysis = null;
        _ocrError = text.trim().isEmpty
            ? 'Текст не распознан. Попробуйте сфотографировать документ '
                'ровнее или введите текст вручную.'
            : null;
      });
    } catch (error) {
      if (!mounted || op != _opId) return;
      setState(() {
        _ocrBusy = false;
        _ocrError = 'Не удалось распознать документ: ${_shortError(error)}';
      });
    } finally {
      await _deleteQuietly(path);
    }
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Файл может быть уже удалён системой.
    }
  }

  String _shortError(Object error) {
    String message;
    if (error is PlatformException) {
      message = error.message ?? error.code;
    } else if (error is FormatException) {
      message = error.message;
    } else {
      message = error.toString();
    }
    message = message.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (message.length > 220) {
      message = '${message.substring(0, 220)}…';
    }
    return message;
  }

  void _startManualInput() {
    if (_ocrBusy || _analysisBusy) return;
    setState(() {
      _hasText = true;
      _ocrError = null;
      _analysisError = null;
      _analysis = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _textFocus.requestFocus();
    });
  }

  void _clearAll() {
    if (_ocrBusy || _analysisBusy) return;
    _opId++;
    _textFocus.unfocus();
    setState(() {
      _hasText = false;
      _textController.clear();
      _analysis = null;
      _ocrError = null;
      _analysisError = null;
    });
  }

  void _onTextChanged(String _) {
    if (_analysis != null || _analysisError != null) {
      setState(() {
        _analysis = null;
        _analysisError = null;
      });
    }
  }

  Future<void> _analyze() async {
    if (_ocrBusy || _analysisBusy) return;
    final text = _textController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Сначала распознайте или введите текст документа'),
        ),
      );
      return;
    }
    _textFocus.unfocus();
    final op = ++_opId;
    final analyzer = ref.read(analyzeDiagnosisTextProvider);
    final client = ref.read(aiClientProvider);
    final gender = ref.read(userNotifierProvider).valueOrNull?.gender ?? 'male';
    setState(() {
      _analysisBusy = true;
      _analysis = null;
      _analysisError = null;
    });
    try {
      final result = await analyzer.execute(
        text: text,
        gender: gender,
        client: client,
      );
      if (!mounted || op != _opId) return;
      setState(() {
        _analysisBusy = false;
        _analysis = result;
      });
    } catch (error) {
      if (!mounted || op != _opId) return;
      setState(() {
        _analysisBusy = false;
        _analysisError = _shortError(error);
      });
    }
  }

  Future<void> _addDisease(DiagnosisMatch match) async {
    final id = match.id;
    if (_adding.contains(id)) return;
    final selected = ref.read(selectedDiseasesProvider).valueOrNull ?? const [];
    if (selected.contains(id)) return;
    setState(() => _adding.add(id));
    try {
      await ref
          .read(selectedDiseasesProvider.notifier)
          .select(id, param: 1);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('«${match.name}» добавлено в дневник')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось добавить запись: ${_shortError(error)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _adding.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedIds =
        ref.watch(selectedDiseasesProvider).valueOrNull ?? const <String>[];
    final busy = _ocrBusy || _analysisBusy;

    return GlassScaffold(
      body: Column(
        children: [
          GlassHeader(
            title: 'Диагноз по фото',
            subtitle: 'Заключение врача → запись в дневник',
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_hasText && !_ocrBusy) _buildIntro(context, busy),
                  if (_ocrBusy) _buildOcrProgress(context),
                  if (_hasText) ...[
                    if (_ocrBusy) const SizedBox(height: 10),
                    _buildTextCard(context, busy),
                    const SizedBox(height: 14),
                    _buildAnalysisSection(context, selectedIds),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntro(BuildContext context, bool busy) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppPalette.primary.withValues(alpha: 0.16),
                ),
                child: const Icon(
                  Icons.document_scanner_rounded,
                  color: AppPalette.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Распознайте заключение врача',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Сфотографируйте или выберите документ. Текст распознаётся '
            'на устройстве (Tesseract, русский язык), фото не сохраняется '
            'и удаляется после обработки. При включённом AI отправляется '
            'только фрагмент с диагнозом без личных данных — AI не ставит '
            'диагноз, а лишь помогает вытащить написанное врачом. Ничего '
            'не добавляется в дневник без вашего нажатия.',
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.45,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.66),
            ),
          ),
          if (_ocrError != null) ...[
            const SizedBox(height: 10),
            _InlineMessage(
              icon: Icons.error_outline_rounded,
              color: AppPalette.danger,
              text: _ocrError!,
            ),
          ],
          const SizedBox(height: 16),
          GlassButton(
            label: 'Сделать фото',
            icon: Icons.photo_camera_rounded,
            onTap: busy ? null : () => _pickAndRecognize(ImageSource.camera),
          ),
          const SizedBox(height: 10),
          GlassButton(
            label: 'Выбрать из галереи',
            icon: Icons.photo_library_rounded,
            secondary: true,
            onTap: busy ? null : () => _pickAndRecognize(ImageSource.gallery),
          ),
          const SizedBox(height: 10),
          GlassButton(
            label: 'Ввести текст вручную',
            icon: Icons.edit_note_rounded,
            secondary: true,
            onTap: busy ? null : _startManualInput,
          ),
        ],
      ),
    );
  }

  Widget _buildOcrProgress(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(16),
      borderRadius: BorderRadius.circular(22),
      child: Row(
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Распознаём документ…',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Обычно занимает несколько секунд',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextCard(BuildContext context, bool busy) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Текст документа',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Проверьте распознанный текст — OCR может ошибаться. '
            'Его можно исправить перед поиском.',
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.4,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.58),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _textController,
            focusNode: _textFocus,
            enabled: !busy,
            onChanged: _onTextChanged,
            minLines: 5,
            maxLines: 10,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Вставьте или введите текст заключения врача…',
            ),
          ),
          if (_ocrError != null) ...[
            const SizedBox(height: 10),
            _InlineMessage(
              icon: Icons.error_outline_rounded,
              color: AppPalette.danger,
              text: _ocrError!,
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              GlassChip(
                label: 'Фото',
                icon: Icons.photo_camera_rounded,
                onTap: busy ? null : () => _pickAndRecognize(ImageSource.camera),
              ),
              GlassChip(
                label: 'Галерея',
                icon: Icons.photo_library_rounded,
                onTap: busy ? null : () => _pickAndRecognize(ImageSource.gallery),
              ),
              GlassChip(
                label: 'Очистить',
                icon: Icons.delete_outline_rounded,
                onTap: busy ? null : _clearAll,
              ),
            ],
          ),
          const SizedBox(height: 14),
          GlassButton(
            label: 'Найти диагнозы',
            icon: Icons.manage_search_rounded,
            loading: _analysisBusy,
            onTap: busy ? null : _analyze,
          ),
          if (_analysisBusy) ...[
            const SizedBox(height: 8),
            Text(
              'Сверяем текст со справочником МКБ-10…',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAnalysisSection(BuildContext context, List<String> selectedIds) {
    if (_analysisError != null) {
      final theme = Theme.of(context);
      return GlassContainer(
        padding: const EdgeInsets.all(16),
        borderRadius: BorderRadius.circular(22),
        tint: AppPalette.danger,
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: AppPalette.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Не удалось разобрать текст: ${_analysisError!}',
                style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
              ),
            ),
          ],
        ),
      );
    }
    final analysis = _analysis;
    if (analysis == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Найдено в документе',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (analysis.matches.isNotEmpty)
              GlassPill(
                label: '${analysis.matches.length}',
                color: AppPalette.danger,
                filled: true,
              ),
          ],
        ),
        const SizedBox(height: 8),
        _AiStatusNote(status: analysis.aiStatus),
        const SizedBox(height: 10),
        if (analysis.matches.isEmpty)
          _EmptyResult(unmatched: analysis.unmatched)
        else ...[
          for (var i = 0; i < analysis.matches.length; i++) ...[
            _DiagnosisMatchCard(
              match: analysis.matches[i],
              alreadySelected: selectedIds.contains(analysis.matches[i].id),
              adding: _adding.contains(analysis.matches[i].id),
              onAdd: () => _addDisease(analysis.matches[i]),
            ),
            if (i < analysis.matches.length - 1) const SizedBox(height: 8),
          ],
          if (analysis.unmatched.isNotEmpty) ...[
            const SizedBox(height: 10),
            _UnmatchedNote(items: analysis.unmatched),
          ],
        ],
        const SizedBox(height: 12),
        Text(
          'My HP не ставит диагноз. Проверьте распознанный текст и '
          'добавляйте только те записи, которые подтвердил врач.',
          style: theme.textTheme.labelSmall?.copyWith(
            height: 1.4,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }
}

class _DiagnosisMatchCard extends StatelessWidget {
  final DiagnosisMatch match;
  final bool alreadySelected;
  final bool adding;
  final VoidCallback onAdd;

  const _DiagnosisMatchCard({
    required this.match,
    required this.alreadySelected,
    required this.adding,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(22),
      tint: match.questionable ? AppPalette.amber : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GlassPill(
                label: match.code,
                icon: Icons.tag_rounded,
                color: AppPalette.danger,
                filled: true,
              ),
              GlassPill(
                label: 'уверенность ${(match.confidence * 100).round()}%',
                icon: Icons.verified_outlined,
                color: AppPalette.mint,
              ),
              if (match.questionable)
                GlassPill(
                  label: 'Под вопросом',
                  icon: Icons.help_outline_rounded,
                  color: AppPalette.amber,
                  filled: true,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            match.name,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          if (match.evidence.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '«${match.evidence}»',
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  height: 1.35,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.66),
                ),
              ),
            ),
          ],
          if (match.reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              match.reason,
              style: theme.textTheme.labelSmall?.copyWith(
                height: 1.35,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.54),
              ),
            ),
          ],
          const SizedBox(height: 10),
          GlassButton(
            label: alreadySelected ? 'Уже в дневнике' : 'Добавить в дневник',
            icon: alreadySelected ? Icons.check_rounded : Icons.add_rounded,
            secondary: alreadySelected,
            loading: adding,
            onTap: alreadySelected || adding ? null : onAdd,
          ),
        ],
      ),
    );
  }
}

class _AiStatusNote extends StatelessWidget {
  final DiagnosisAiStatus status;

  const _AiStatusNote({required this.status});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, color, text) = switch (status) {
      DiagnosisAiStatus.used => (
          Icons.auto_awesome_rounded,
          AppPalette.mint,
          'AI помог извлечь формулировки, справочник МКБ-10 проверил совпадения.',
        ),
      DiagnosisAiStatus.notConfigured => (
          Icons.info_outline_rounded,
          AppPalette.primary,
          'AI не настроен — использован локальный поиск по коду МКБ-10 и названию.',
        ),
      DiagnosisAiStatus.fallback => (
          Icons.cloud_off_rounded,
          AppPalette.amber,
          'AI недоступен — показан локальный результат по коду и названию.',
        ),
    };
    return GlassContainer(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      borderRadius: BorderRadius.circular(16),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.labelSmall?.copyWith(
                height: 1.35,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyResult extends StatelessWidget {
  final List<String> unmatched;

  const _EmptyResult({required this.unmatched});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassContainer(
      padding: const EdgeInsets.all(18),
      borderRadius: BorderRadius.circular(22),
      child: Column(
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 34,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 8),
          Text(
            'Диагнозы в тексте не найдены',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Проверьте распознанный текст или добавьте болезнь вручную '
            'в разделе «Болезни».',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.4,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          if (unmatched.isNotEmpty) ...[
            const SizedBox(height: 12),
            _UnmatchedNote(items: unmatched),
          ],
        ],
      ),
    );
  }
}

class _UnmatchedNote extends StatelessWidget {
  final List<String> items;

  const _UnmatchedNote({required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _InlineMessage(
      icon: Icons.help_outline_rounded,
      color: AppPalette.amber,
      text: 'Не удалось сопоставить со справочником: ${items.join(', ')}. '
          'При необходимости добавьте запись вручную.',
      textStyle: theme.textTheme.labelSmall?.copyWith(
        height: 1.4,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
      ),
    );
  }
}

class _InlineMessage extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  final TextStyle? textStyle;

  const _InlineMessage({
    required this.icon,
    required this.color,
    required this.text,
    this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 17, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: textStyle ??
                theme.textTheme.bodySmall?.copyWith(
                  height: 1.4,
                  color: color == AppPalette.danger
                      ? theme.colorScheme.onSurface.withValues(alpha: 0.8)
                      : theme.colorScheme.onSurface.withValues(alpha: 0.62),
                ),
          ),
        ),
      ],
    );
  }
}
