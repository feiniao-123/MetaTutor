import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:metatutor/provider.dart';

void main() {
  test('远程地址只允许 https', () {
    expect(
      () => const ProviderConfig('http://example.com', 'm', 'key').endpoint,
      throwsFormatException,
    );
    expect(
      () => const ProviderConfig('https://example.com', 'm', '').endpoint,
      throwsFormatException,
    );
    expect(
      const ProviderConfig('https://example.com/v1/', 'm', 'key').endpoint.path,
      '/v1/chat/completions',
    );
  });
  for (final (suffix, success) in [
    ('', false),
    ('data: {"choices":[{"finish_reason":"length"}]}\n\n', false),
    ('data: {"choices":[{"finish_reason":"stop"}]}\n\n', true),
  ]) {
    test('截断检测及兼容结束标记 $suffix', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final client = HttpClient();
      addTearDown(() async {
        client.close(force: true);
        await server.close(force: true);
      });
      final c = ProviderConfig(
        'http://127.0.0.1:${server.port}',
        'test',
        'dummy',
      );
      final reply = server.first.then((req) async {
        await req.drain<void>();
        req.response.write(
          'data: {"choices":[{"delta":{"content":"half"}}]}\n\n$suffix',
        );
        await req.response.close();
      });
      final result = c.ask(client, [], 'topic').join();
      if (success) {
        expect(await result, 'half');
      } else {
        await expectLater(result, throwsFormatException);
      }
      await reply;
    });
  }
  for (final responses in [true, false]) {
    test('兼容中转接口 stream=$responses', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final client = HttpClient();
      addTearDown(() async {
        client.close(force: true);
        await server.close(force: true);
      });
      final config = ProviderConfig(
        'http://127.0.0.1:${server.port}',
        'demo',
        'testing',
        responses: responses,
      );
      final got = server.first.then((r) async {
        expect(
          r.uri.path,
          responses ? '/v1/responses' : '/v1/chat/completions',
        );
        expect(r.headers.value('Authorization'), 'Bearer testing');
        final d = jsonDecode(await utf8.decoder.bind(r).join());
        expect(d[responses ? 'input' : 'messages'].last['content'], '你好');
        r.response.headers.contentType = ContentType(
          'text',
          'event-stream',
          charset: 'utf-8',
        );
        for (final word in ['第一', '步']) {
          final item = responses
              ? {'type': 'response.output_text.delta', 'delta': word}
              : {
                  'choices': [
                    {
                      'delta': {'content': word},
                    },
                  ],
                };
          r.response.write('data: ${jsonEncode(item)}\n\n');
        }
        r.response.write('data: [DONE]\n\n');
        await r.response.close();
      });
      final text = await config.ask(client, [
        {'role': 'user', 'content': '你好'},
      ], '任务').join();
      await got;
      expect(text, '第一步');
    });
  }
}
