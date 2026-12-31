import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:metatutor/library.dart';

void main() {
  final helper = File('../dist/graph_bridge/graph_bridge.exe').absolute;
  test('Windows memory bridge: import, create, merge, refresh, undo', () async {
    final temp = Directory.systemTemp.createTempSync('metatutor_graph_');
    addTearDown(() => temp.deleteSync(recursive: true));
    final l = Library((r) => bridge(r, helper: helper, profile: temp.path));
    Future<void> send(String op, [Data args = const {}]) async {
      expect(await l.send(op, args), isTrue, reason: l.error);
    }

    await send('read', {
      'legacy': ['', '', '位置实验'],
    });
    expect(l.note(2), '位置实验');
    await send('create', {'name': '融合基础', 'note': '本地备注', 'x': 310, 'y': 280});
    final key = l.focus!;
    await send('merge', {'id': key, 'target': 'weight'});
    expect(l.note(2), contains('本地备注'));
    expect(l.find('融合基础'), ['weight']);
    await send('read');
    await send('undo');
    expect(l.nodes[key]?['note'], '本地备注');
    expect(l.note(2), '位置实验');
  }, skip: !Platform.isWindows || !helper.existsSync());
}
