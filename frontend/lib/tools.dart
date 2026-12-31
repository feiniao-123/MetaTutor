import 'dart:async';
import 'dart:io';
import 'dart:convert';

typedef Obj = Map<String, dynamic>;

class Mcp {
  final Process p;
  final StreamIterator<String> lines;
  int seq = 0;
  Mcp(this.p)
    : lines = StreamIterator(
        p.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      ) {
    p.stderr.drain<void>();
  }
  static Future<Mcp> start(String path, String args) async {
    if (!File(path).isAbsolute ||
        !File(path).existsSync() ||
        (Platform.isWindows && !path.toLowerCase().endsWith('.exe'))) {
      throw const FormatException('请填写可信程序的绝对路径');
    }
    final m = Mcp(
      await Process.start(
        path,
        List<String>.from(jsonDecode(args)),
        includeParentEnvironment: false,
        environment: {
          for (final e in Platform.environment.entries)
            if ([
              'systemroot',
              'path',
              'temp',
              'tmp',
              'windir',
              'userprofile',
              'localappdata',
              'appdata',
            ].contains(e.key.toLowerCase()))
              e.key: e.value,
        },
      ),
    );
    try {
      final info = await m.rpc('initialize', {
        'protocolVersion': '2025-11-25',
        'capabilities': {},
        'clientInfo': {'name': 'MetaTutor', 'version': '1.0'},
      });
      if (![
        '2025-11-25',
        '2025-06-18',
        '2025-03-26',
        '2024-11-05',
      ].contains(info['protocolVersion'])) {
        throw const FormatException('协议版本不支持');
      }
      m.send({'method': 'notifications/initialized'});
      return m;
    } catch (_) {
      m.close();
      rethrow;
    }
  }

  void send(Obj body) =>
      p.stdin.add(utf8.encode('${jsonEncode({'jsonrpc': '2.0', ...body})}\n'));
  Future<Obj> rpc(String method, Obj params) async {
    final id = ++seq;
    send({'id': id, 'method': method, 'params': params});
    final deadline = DateTime.now().add(const Duration(seconds: 25));
    while (await lines.moveNext().timeout(
      deadline.difference(DateTime.now()),
    )) {
      if (lines.current.length > 1000000) throw const FormatException('工具结果过长');
      final data = jsonDecode(lines.current) as Obj;
      if (data.containsKey('method')) {
        if (data.containsKey('id')) {
          send({
            'id': data['id'],
            if (data['method'] == 'ping')
              'result': {}
            else
              'error': {'code': -32601, 'message': 'Unsupported'},
          });
        }
        continue;
      }
      if (data['id'] != id) continue;
      if (data['error'] != null) throw const FormatException('MCP 请求失败');
      return data['result'] as Obj;
    }
    throw const FormatException('MCP 服务已退出');
  }

  Future<List<Obj>> list() async =>
      List<Obj>.from((await rpc('tools/list', {}))['tools']);
  void close() {
    lines.cancel();
    p.stdin.close().catchError((Object _) {});
    p.kill();
  }
}
