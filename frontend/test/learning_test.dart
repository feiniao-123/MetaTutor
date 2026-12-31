import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metatutor/main.dart';
import 'package:metatutor/library.dart';
import 'package:metatutor/tools.dart';

void main() {
  test('年级模板、问答提取、重复同步、节点与对话删除', () async {
    final dir = Directory.systemTemp.createTempSync('learn_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final l = Library(
      (r) => bridge(
        r,
        helper: File('../dist/graph_bridge/graph_bridge.exe').absolute,
        profile: dir.path,
      ),
    );
    final snap = {
      'grade': '研三',
      'seeds': seeds('研三'),
      'chats': [
        {
          'id': 'a',
          'node': 'kf',
          'messages': [
            {'role': 'user', 'content': '什么是傅里叶变换？'},
            {'role': 'assistant', 'content': '**傅里叶变换**能展示**频谱**。'},
          ],
        },
      ],
    };
    expect(await l.send('read', snap), true, reason: l.error);
    expect(
      l.nodes.values.map((n) => n['year']).toSet(),
      containsAll(years.keys),
    );
    expect(l.data['dialogs']['a'], ['kf']);
    expect(l.find('频谱'), isEmpty);
    expect(
      await l.send('approve', {
        'id': 'kf',
        'cid': 'a',
        'approved': [
          {'name': '频谱', 'summary': '频率分布'},
        ],
      }),
      true,
      reason: l.error,
    );
    expect(l.parent(l.find('频谱').single), l.parent('kf'));
    expect(l.find('傅里叶变换'), isEmpty);
    final rev = l.data['rev'];
    await l.send('read', snap);
    expect(l.data['rev'], rev);
    final key = l.find('频谱').single;
    expect(l.nodes[key]!['status'], isNot('verified'));
    expect(await l.send('delete', {'id': key}), true, reason: l.error);
    await l.send('read', snap);
    expect(l.find('频谱'), isEmpty);
    await l.send('read', {'chats': []});
    expect(l.data['dialogs'], isEmpty);
  }, skip: !Platform.isWindows);
  test('本地 MCP 握手、枚举和执行', () async {
    final py = File('../.venv/Scripts/python.exe').absolute;
    final m = await Mcp.start(
      py.path,
      jsonEncode([
        '-u',
        '-c',
        '''
import sys,json
ready=False
for line in sys.stdin:
 r=json.loads(line)
 if r["method"]=="notifications/initialized":
  ready=True
  continue
 if r["method"]=="initialize": result={"protocolVersion":r["params"]["protocolVersion"]}
 elif ready and r["method"]=="tools/list": result={"tools":[{"name":"echo"}]}
 elif ready and r["method"]=="tools/call": result={"content":r["params"]["arguments"]}
 else: break
 print(json.dumps({"jsonrpc":"2.0","id":r["id"],"result":result}))
''',
      ]),
    );
    addTearDown(m.close);
    expect((await m.list()).single['name'], 'echo');
    expect(
      (await m.rpc('tools/call', {
        'name': 'echo',
        'arguments': {'v': 42},
      }))['content']['v'],
      42,
    );
  }, skip: !File('../.venv/Scripts/python.exe').existsSync());
}
