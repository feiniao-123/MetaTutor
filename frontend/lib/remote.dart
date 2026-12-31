import 'dart:io';
import 'dart:convert';
import 'dart:async';

typedef Json = Map<String, dynamic>;

enum SearchService {
  exa('Exa', 'https://mcp.exa.ai/mcp', {
    'web_search_exa',
    'web_fetch_exa',
    'crawling_exa',
  }),
  zhihu('知乎', 'https://developer.zhihu.com/api/mcp/v1', {
    'zhihu_search',
    'global_search',
    'hot_list',
    'zhida',
  });

  final String label, url;
  final Set<String> allowed;
  const SearchService(this.label, this.url, this.allowed);
}

class RemoteMcp {
  final SearchService service;
  final String token;
  final Uri endpoint;
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  String? session, protocol;
  int seq = 0;
  RemoteMcp(this.service, {this.token = '', Uri? loopback})
    : endpoint = loopback ?? Uri.parse(service.url) {
    if (loopback != null &&
        (loopback.host != '127.0.0.1' || token.isNotEmpty)) {
      throw ArgumentError('仅用于本机测试');
    }
  }
  Future<Json> rpc(String method, [Json params = const {}]) =>
      _post(method, params).timeout(const Duration(seconds: 35));
  Future<Json> _post(String method, Json params) async {
    final id = ++seq;
    final notify = method.startsWith('notifications/');
    final req = await _http.postUrl(endpoint);
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    req.headers.set('Accept', 'application/json, text/event-stream');
    if (protocol != null) req.headers.set('MCP-Protocol-Version', protocol!);
    if (session != null) req.headers.set('Mcp-Session-Id', session!);
    if (service == SearchService.zhihu) {
      if (token.isEmpty) {
        throw const FormatException('请先在设置中配置知乎 Access Secret');
      }
      req.headers.set('Authorization', 'Bearer $token');
    }
    req.add(
      utf8.encode(
        jsonEncode({
          'jsonrpc': '2.0',
          if (!notify) 'id': id,
          'method': method,
          'params': params,
        }),
      ),
    );
    final res = await req.close();
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw FormatException(
        '${service.label} · ${switch (res.statusCode) {
          401 || 403 => '请检查授权或访问权限',
          429 => '调用频率或额度受限',
          _ => '连接失败（HTTP ${res.statusCode}）',
        }}',
      );
    }
    session ??= res.headers.value('Mcp-Session-Id');
    if (notify) {
      await res.drain<void>();
      return {};
    }
    int length = 0;
    final lines = res
        .map((bytes) {
          length += bytes.length;
          if (length > 2000000) throw const FormatException('搜索结果过大，请缩小范围');
          return bytes;
        })
        .transform(utf8.decoder);
    Json? parse(String text) {
      final obj = jsonDecode(text);
      if (obj is! Json || obj['id'] != id) return null;
      final r = obj['result'];
      if (service == SearchService.exa && r is Json && r['isError'] == true) {
        final detail = r['content'].toString();

        if (RegExp(
          'quota|limit|credits',
          caseSensitive: false,
        ).hasMatch(detail)) {
          throw const FormatException('Exa 搜索额度或频率受限，请稍后重试。');
        }
      }
      if (r is! Json || r['isError'] == true) {
        throw FormatException('${service.label} 工具调用失败，请核对参数或服务额度');
      }
      return r;
    }

    if (res.headers.contentType?.mimeType == 'text/event-stream') {
      final data = <String>[];
      await for (final line in lines.transform(const LineSplitter())) {
        if (line.startsWith('data:')) data.add(line.substring(5).trimLeft());
        if (line.isEmpty && data.isNotEmpty) {
          final result = parse(data.join('\n'));
          data.clear();
          if (result != null) return result;
        }
      }
      if (data.isNotEmpty) {
        final result = parse(data.join('\n'));
        if (result != null) return result;
      }
    } else {
      final result = parse(await lines.join());
      if (result != null) return result;
    }
    throw const FormatException('服务未返回匹配的 MCP 响应');
  }

  Future<List<Json>> discover() async {
    final info = await rpc('initialize', {
      'protocolVersion': '2025-11-25',
      'clientInfo': {'name': 'MetaTutor', 'version': '1.0'},
      'capabilities': {},
    });
    protocol = info['protocolVersion'];
    if (!['2025-11-25', '2025-06-18', '2025-03-26'].contains(protocol)) {
      throw const FormatException('不支持此 MCP 版本');
    }
    await rpc('notifications/initialized');
    final list = await rpc('tools/list');
    final result = List<Json>.from(list['tools'])
        .where((t) => service.allowed.contains(t['name']))
        .toList();
    if (result.isEmpty) throw const FormatException('未发现支持的搜索工具');
    return result;
  }

  Future<Json> call(String name, Json args) {
    if (!service.allowed.contains(name)) throw const FormatException('未授权的工具');
    return rpc('tools/call', {'name': name, 'arguments': args});
  }

  void close() => _http.close(force: true);
}
