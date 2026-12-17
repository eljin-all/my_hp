import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/config/ai_config.dart';
import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/security/secure_secret_store.dart';
import 'package:project_hp/features/ai/data/ai_chat_repository.dart';
import 'package:project_hp/features/ai/data/ai_direct_client.dart';
import 'package:project_hp/features/ai/data/ai_proxy_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/services/ai_context_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_prompt_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_response_validator.dart';
import 'package:project_hp/features/ai/domain/services/catalog_retriever.dart';
import 'package:project_hp/features/ai/domain/use_cases/send_ai_message.dart';

final aiChatRepositoryProvider = Provider<AiChatRepository>((ref) {
  return AiChatRepository(ref.watch(appDatabaseProvider));
});

final catalogRetrieverProvider = Provider<CatalogRetriever>((ref) {
  return CatalogRetriever(ref.watch(catalogRepositoryProvider));
});

final aiClientProvider = Provider<AiClient>((ref) {
  final secrets = ref.watch(secureSecretStoreProvider);
  final client = AiConfig.useProxy
      ? ProxyAiClient(
          tokenLoader: () => secrets.read(SecureSecretStore.keyAiProxyToken),
        )
      : DirectOpenCodeClient(
          apiKeyLoader: () => secrets.read(SecureSecretStore.keyAiApiKey),
        );
  ref.onDispose(() {
    client.dispose();
  });
  return client;
});

final aiPromptBuilderProvider = Provider<AiPromptBuilder>((ref) {
  return AiPromptBuilder();
});

final aiContextBuilderProvider = Provider<AiContextBuilder>((ref) {
  return AiContextBuilder(ref.watch(catalogRetrieverProvider));
});

final aiResponseValidatorProvider = Provider<AiResponseValidator>((ref) {
  return AiResponseValidator(ref.watch(catalogRetrieverProvider));
});

final sendAiMessageProvider = Provider<SendAiMessage>((ref) {
  return SendAiMessage(
    contextBuilder: ref.watch(aiContextBuilderProvider),
    validator: ref.watch(aiResponseValidatorProvider),
    prompts: ref.watch(aiPromptBuilderProvider),
  );
});

/// Показывает, настроен ли AI-транспорт (ключ/прокси).
final aiConfiguredProvider = FutureProvider<bool>((ref) async {
  final client = ref.watch(aiClientProvider);
  return client.isConfigured();
});
