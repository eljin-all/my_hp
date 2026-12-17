import 'package:flutter/material.dart';

import 'package:project_hp/core/presentation/widgets/glass.dart';

enum BackupPassphraseMode { export, import }

class BackupPassphraseSheet extends StatefulWidget {
  final BackupPassphraseMode mode;
  final String? fileName;

  const BackupPassphraseSheet({
    super.key,
    required this.mode,
    this.fileName,
  });

  @override
  State<BackupPassphraseSheet> createState() => _BackupPassphraseSheetState();
}

class _BackupPassphraseSheetState extends State<BackupPassphraseSheet> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscure = true;
  String? _error;

  bool get _isExport => widget.mode == BackupPassphraseMode.export;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    final password = _passwordController.text;
    if (password.length < 6) {
      setState(() => _error = 'Пароль должен быть не короче 6 символов');
      return;
    }
    if (_isExport && _confirmController.text != password) {
      setState(() => _error = 'Пароли не совпадают');
      return;
    }
    Navigator.pop(context, password);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const GlassHandle(),
        Row(
          children: [
            Expanded(
              child: Text(
                _isExport ? 'Зашифрованный бэкап' : 'Импорт бэкапа',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            GlassIconButton(
              icon: Icons.close_rounded,
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _isExport
              ? 'Данные шифруются на устройстве (AES-256-GCM, PBKDF2). '
                  'Пароль нигде не сохраняется — без него восстановить бэкап нельзя. '
                  'Ключи AI из защищённого хранилища в файл не попадают.'
              : 'Введите пароль, которым был зашифрован файл'
                  '${widget.fileName == null || widget.fileName!.isEmpty ? '' : ' «${widget.fileName}»'}. '
                  'Текущие данные будут заменены содержимым бэкапа.',
          style: theme.textTheme.bodySmall?.copyWith(
            height: 1.45,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _passwordController,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: 'Пароль',
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            suffixIcon: IconButton(
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        if (_isExport) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _confirmController,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Повторите пароль',
              prefixIcon: Icon(Icons.lock_reset_rounded),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: GlassButton(
            label: _isExport ? 'Создать бэкап' : 'Восстановить',
            icon: _isExport ? Icons.lock_rounded : Icons.restore_rounded,
            onTap: _submit,
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
