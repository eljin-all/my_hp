import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:project_hp/features/ai/data/ai_direct_client.dart';
import 'package:project_hp/features/ai/data/ai_proxy_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';

AiChatRequest _request() => const AiChatRequest(
      messages: [AiRequestMessage(role: 'user', content: 'Привет')],
    );

void main() {
  test('DirectOpenCodeClient: обычный JSON-ответ, заголовки и onDelta',
      () async {
    late http.Request captured;
    final client = DirectOpenCodeClient(
      apiKey: 'test-key',
      baseUrl: 'https://example.test/v1/',
      model: 'test-model',
      clientFactory: () => MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '{"reply":"ok"}'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    var delta = '';
    final content = await client.complete(
      _request(),
      onDelta: (value) => delta = value,
    );

    expect(await client.isConfigured(), isTrue);
    expect(client.backendId, 'direct');
    expect(content, '{"reply":"ok"}');
    expect(delta, content);
    expect(
      captured.url.toString(),
      'https://example.test/v1/chat/completions',
    );
    expect(captured.headers['Authorization'], 'Bearer test-key');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['model'], 'test-model');
    expect(body['stream'], true);
    expect(body['response_format'], {'type': 'json_object'});
  });

  test('DirectOpenCodeClient: SSE-стриминг отдаёт накопленный текст', () async {
    final chunk1 = jsonEncode({
      'choices': [
        {
          'delta': {'content': '{"reply":'},
        },
      ],
    });
    final chunk2 = jsonEncode({
      'choices': [
        {
          'delta': {'content': '"привет"}'},
        },
      ],
    });
    final sseBody = 'data: $chunk1\n\n'
        'data: $chunk2\n\n'
        'data: [DONE]\n\n';
    final client = DirectOpenCodeClient(
      apiKey: 'test-key',
      baseUrl: 'https://example.test/v1',
      clientFactory: () => MockClient((request) async {
        return http.Response.bytes(
          utf8.encode(sseBody),
          200,
          headers: {'content-type': 'text/event-stream; charset=utf-8'},
        );
      }),
    );

    final deltas = <String>[];
    final content = await client.complete(
      _request(),
      onDelta: deltas.add,
    );

    expect(content, '{"reply":"привет"}');
    expect(deltas, ['{"reply":', '{"reply":"привет"}']);
  });

  test('DirectOpenCodeClient: повторяет запрос после 5xx', () async {
    var attempts = 0;
    final client = DirectOpenCodeClient(
      apiKey: 'test-key',
      baseUrl: 'https://example.test/v1',
      maxRetries: 2,
      retryBaseDelay: const Duration(milliseconds: 1),
      clientFactory: () => MockClient((request) async {
        attempts++;
        if (attempts < 3) {
          return http.Response('server error', 500);
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '{"reply":"ok"}'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final content = await client.complete(_request());
    expect(content, '{"reply":"ok"}');
    expect(attempts, 3);
  });

  test('DirectOpenCodeClient: 400 из-за response_format повторяется без него',
      () async {
    var attempts = 0;
    final client = DirectOpenCodeClient(
      apiKey: 'test-key',
      baseUrl: 'https://example.test/v1',
      retryBaseDelay: const Duration(milliseconds: 1),
      clientFactory: () => MockClient((request) async {
        attempts++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body.containsKey('response_format')) {
          return http.Response('bad response_format', 400);
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '{"reply":"ok"}'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final content = await client.complete(_request());
    expect(content, '{"reply":"ok"}');
    expect(attempts, 2);
  });

  test('DirectOpenCodeClient: ошибки ключа и 401/429 маппятся в AiException',
      () async {
    final noKey = DirectOpenCodeClient(
      apiKey: 'YOUR_KEY',
      clientFactory: () => MockClient((_) async => http.Response('', 200)),
    );
    expect(await noKey.isConfigured(), isFalse);
    await expectLater(
      noKey.complete(_request()),
      throwsA(
        isA<AiException>().having(
          (e) => e.type,
          'type',
          AiErrorType.notConfigured,
        ),
      ),
    );

    final unauthorized = DirectOpenCodeClient(
      apiKey: 'test-key',
      clientFactory: () => MockClient((_) async => http.Response('', 401)),
    );
    await expectLater(
      unauthorized.complete(_request()),
      throwsA(
        isA<AiException>().having(
          (e) => e.type,
          'type',
          AiErrorType.unauthorized,
        ),
      ),
    );

    final rateLimited = DirectOpenCodeClient(
      apiKey: 'test-key',
      clientFactory: () => MockClient((_) async => http.Response('', 429)),
    );
    await expectLater(
      rateLimited.complete(_request()),
      throwsA(
        isA<AiException>().having(
          (e) => e.type,
          'type',
          AiErrorType.rateLimited,
        ),
      ),
    );
  });

  test('отмена запроса не уходит в ретраи и бросает cancelled', () async {
    var calls = 0;
    final client = DirectOpenCodeClient(
      apiKey: 'test-key',
      baseUrl: 'https://example.test/v1',
      retryBaseDelay: const Duration(milliseconds: 1),
      clientFactory: () => MockClient((_) async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 80));
        return http.Response('{}', 200);
      }),
    );

    final token = AiCancellationToken();
    final future = client.complete(_request(), cancellation: token);
    await Future<void>.delayed(const Duration(milliseconds: 15));
    token.cancel();
    await client.cancel();

    await expectLater(
      future,
      throwsA(
        isA<AiException>().having(
          (e) => e.type,
          'type',
          AiErrorType.cancelled,
        ),
      ),
    );
    expect(calls, 1);

    final preCancelled = AiCancellationToken()..cancel();
    await expectLater(
      client.complete(_request(), cancellation: preCancelled),
      throwsA(
        isA<AiException>().having(
          (e) => e.type,
          'type',
          AiErrorType.cancelled,
        ),
      ),
    );
  });

  test('ProxyAiClient: шлёт запрос через прокси и добавляет токен', () async {
    late http.Request captured;
    final client = ProxyAiClient(
      baseUrl: 'https://proxy.test/',
      model: 'test-model',
      tokenLoader: () async => 'proxy-token',
      clientFactory: () => MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '{"reply":"ok"}'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    expect(await client.isConfigured(), isTrue);
    expect(client.backendId, 'proxy');
    final content = await client.complete(_request());
    expect(content, '{"reply":"ok"}');
    expect(
      captured.url.toString(),
      'https://proxy.test/v1/chat/completions',
    );
    expect(captured.headers['Authorization'], 'Bearer proxy-token');
    expect(captured.headers.containsKey('x-opencode-session'), isFalse);
  });
}
