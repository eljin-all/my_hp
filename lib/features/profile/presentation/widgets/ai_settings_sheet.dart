import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/config/ai_config.dart';
import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/security/secure_secret_store.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/ai/presentation/ai_providers.dart';

class AiSettingsSheet extends ConsumerStatefulWidget {
  const AiSettingsSheet({super.key});

  @override
  ConsumerState<AiSettingsSheet> createState() => _AiSettingsSheetState();
}

class _AiSettingsSheetState extends ConsumerState<AiSettingsSheet> {
  final _controller = TextEditingController();
  bool _obscure = true;
  bool _loading = true;
  bool _saving = false;

  String get _secretKey => AiConfig.useProxy
      ? SecureSecretStore.keyAiProxyToken
      : SecureSecretStore.keyAiApiKey;

  String get _fieldLabel => AiConfig.useProxy
      ? 'Токен AI-прокси (если включён на сервере)'
      : 'Ключ OpenCode Go';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final value = await ref.read(secureSecretStoreProvider).read(_secretKey);
    if (!mounted) return;
    setState(() {
      if (value != null) _controller.text = value;
      _loading = false;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await ref
        .read(secureSecretStoreProvider)
        .write(_secretKey, _controller.text.trim());
    ref.invalidate(aiConfiguredProvider);
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  Future<void> _clear() async {
    setState(() => _saving = true);
    await ref.read(secureSecretStoreProvider).write(_secretKey, null);
    ref.invalidate(aiConfiguredProvider);
    if (!mounted) return;
    _controller.clear();
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Сохранённый секрет удалён')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseUrl = AiConfig.useProxy
        ? AiConfig.proxyBaseUrl
        : AiConfig.directBaseUrl;
    final proxyBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final endpoint = AiConfig.useProxy
        ? '$proxyBase/v1/chat/completions'
        : '$proxyBase/chat/completions';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const GlassHandle(),
        Text(
          'Настройки AI',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Режим: ${AiConfig.useProxy ? 'production-прокси (ключ не в APK)' : 'dev, прямой запрос'}\n'
          'Бэкенд: ${AiConfig.backendLabel}\n'
          'Модель: ${AiConfig.model}\n'
          'Endpoint: $endpoint\n\n'
          'Файлы dev-конфигурации:\n'
          '• ${AiConfig.secretsPath}\n'
          '• lib/core/config/ai_config.dart\n\n'
          'Секрет ниже хранится в защищённом хранилище устройства '
          '(Keychain / Android Keystore) и не попадает в SQLite, бэкапы и git.',
          style: theme.textTheme.bodySmall?.copyWith(
            height: 1.45,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _controller,
          enabled: !_loading && !_saving,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: _fieldLabel,
            prefixIcon: const Icon(Icons.key_rounded),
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
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: GlassButton(
                label: 'Очистить',
                secondary: true,
                loading: _saving,
                onTap: _loading ? null : _clear,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassButton(
                label: 'Сохранить',
                icon: Icons.check_rounded,
                color: AppPalette.primary,
                loading: _saving,
                onTap: _loading ? null : _save,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Понятно'),
        ),
      ],
    );
  }
}
