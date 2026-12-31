import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:metatutor/main.dart';
import 'package:metatutor/workspace.dart';
import 'package:metatutor/library.dart';
import 'package:metatutor/provider.dart';

void main() {
  test('大一默认收起四则，保留导数和跨空间关系', () async {
    final temp = Directory.systemTemp.createTempSync('prior_');
    addTearDown(() => temp.deleteSync(recursive: true));
    final l = Library(
      (r) => bridge(
        r,
        profile: temp.path,
        helper: File('../dist/graph_bridge/graph_bridge.exe').absolute,
      ),
    );
    final payload = {'grade': '大一', 'seeds': seeds('大一')};
    expect(await l.send('read', payload), true, reason: l.error);
    expect(l.topic, '极限');
    expect(l.visible('mul'), false);
    final key = l.find('四则运算').single;
    expect(l.visible(key), isFalse);
    expect(l.nodes[key]!['status'], 'unseen');
    expect(l.standing(l.nodes[key]!), '推定已学');
    expect(
      l.edges.any((e) => l.name(e['from']) == '导数' && e['to'] == 'motion'),
      true,
    );
    final rev = l.data['rev'];
    await l.send('read', payload);
    expect(l.data['rev'], rev);
    expect(await l.send('review', {'id': key}), true);
    await l.send('read', payload);
    expect(l.visible(key), isTrue);
    expect(l.background, contains('四则运算'));
    expect(l.standing(l.nodes[key]!), '需要补习');
    await l.send('review', {'id': key});
    expect(l.visible(key), isFalse);
    final derivative = l.nodes.keys.singleWhere((k) => l.name(k) == '导数');
    final calculus = l.nodes.keys.singleWhere((k) => l.name(k) == '微积分');
    expect(l.visible(derivative), isTrue);
    expect(await l.send('compact', {'id': calculus}), isTrue, reason: l.error);
    expect(l.visible(derivative), isFalse);
    expect(l.nodes[derivative]!['status'], 'unseen');
    final basis = teachingContext(l, calculus);
    expect(basis['年级推定起点'], contains('导数'));
    expect(basis['已验证起点'], isNot(contains('导数')));
    expect(l.visible(l.find('条件概率').first), isTrue);
    await l.send('review', {'id': derivative});
    expect(l.visible(derivative), isTrue);
    expect(teachingContext(l, calculus)['年级推定起点'], isNot(contains('导数')));
    await l.send('read', {
      'chats': [
        {
          'id': 'pre',
          'node': key,
          'messages': [
            {'role': 'user', 'content': '先算哪一步'},
          ],
        },
      ],
    });
    expect(l.visible(key), isTrue);
    await l.send('read', {'chats': []});
    expect(l.visible(key), isFalse);
    l.showBasics = true;
    expect(l.visible(key), isTrue);
  }, skip: !Platform.isWindows);
  testWidgets('空间总览、平面跳转和滚轮缩放，设置可切换', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 860);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final w = Workspace()..grade = '大一';
    final lib = Library(
      (r) async => {
        'nodes': <String, Data>{
          for (final k in ['数学', '物理', '导数', '速度'])
            k: {
              'name': k,
              'note': '',
              'history': [],
              'folded': false,
              'aliases': [],
              if (k == '数学' || k == '物理')
                'kind': 'space'
              else
                'space': k == '导数' ? '数学' : '物理',
            },
        },
        'edges': <Data>[
          {'from': '导数', 'to': '速度', 'type': 'bridge', 'reason': '变化率'},
        ],
      },
    );
    await t.pumpWidget(
      MainApp(
        w,
        library: lib,
        config: const ProviderConfig(
          'https://example.com/v1',
          'sample',
          'fake',
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String name) async {
      final item = find.text(name).last;
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await tap('知识图谱');
    expect(find.text('全部空间'), findsOneWidget);
    await tap('数学');
    expect(find.text('导数'), findsOneWidget);
    final p = t.getCenter(find.text('导数'));
    await t.sendEventToBinding(
      PointerScrollEvent(
        position: p,
        scrollDelta: const Offset(0, -100),
        kind: PointerDeviceKind.mouse,
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('120%'), findsOneWidget);
    await tap('速度');
    expect(lib.focus, '速度');
    expect(lib.parent(lib.focus), '物理');
    await tap('设置');
    await tap('工具');
    expect(find.text('知乎 · 官方 MCP'), findsOneWidget);
    await tap('外观');
    expect(find.byType(Slider), findsOneWidget);
    await tap('通用');
    await tap('显示早期基础知识');
    expect(w.showBasics, true);
  });
}
