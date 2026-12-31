import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metatutor/remote.dart';

void main() {
  test('远程 MCP SSE 解析、会话、只读工具白名单', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      final body = jsonDecode(await utf8.decoder.bind(req).join());
      final method = body['method'];
      final res = req.response;
      if (method == 'initialize') {
        res.headers.set('mcp-session-id', 'meta');
      } else {
        expect(req.headers.value('mcp-session-id'), 'meta');
        expect(req.headers.value('mcp-protocol-version'), '2025-11-25');
      }
      if (method == 'notifications/initialized') {
        res.statusCode = 202;
        await res.close();
        return;
      }
      final result = method == 'initialize'
          ? {'protocolVersion': '2025-11-25'}
          : method == 'tools/list'
          ? {
              'tools': [
                {'name': 'web_search_exa'},
                {'name': 'unapproved'},
              ],
            }
          : {
              'content': [
                {'type': 'text', 'text': 'sample'},
              ],
            };
      res.headers.contentType = ContentType(
        'text',
        'event-stream',
        charset: 'utf-8',
      );
      res.write(
        'data: ${jsonEncode({"jsonrpc": "2.0", "id": body["id"], "result": result})}\n\n',
      );
      await res.close();
    });
    final m = RemoteMcp(
      SearchService.exa,
      loopback: Uri.parse('http://127.0.0.1:${server.port}'),
    );
    addTearDown(m.close);
    expect((await m.discover()).single['name'], 'web_search_exa');
    expect(
      (await m.call('web_search_exa', {}))['content'][0]['text'],
      'sample',
    );
    expect(() => m.call('unapproved', {}), throwsFormatException);
  });
}
