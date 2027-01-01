import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:metatutor/main.dart';
import 'package:metatutor/workspace.dart';
import 'package:metatutor/library.dart';
import 'package:metatutor/provider.dart';

void main() {
  test('主题和配色在重启后保留', () {
    final dir = Directory.systemTemp.createTempSync('theme_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/state.json');
    Workspace(file)
      ..appearance = 'night'
      ..palette = 3
      ..save();
    final saved = Workspace(file)..load();
    expect(saved.appearance, 'night');
    expect(saved.palette, 3);
  });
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
    final vehicle = l.spaces.firstWhere((k) => l.name(k) == '智能车定位');
    expect(l.project(vehicle), true);
    expect(
      l.spaceLinks.any((e) => e['to'] == vehicle && e['type'] == 'support'),
      true,
    );
    final subject = l.spaces.firstWhere((k) => !l.project(k));
    expect(
      await l.send('create', {
        'name': '课堂项目',
        'kind': 'space',
        'spaceRole': 'project',
        'subjects': [subject],
        'note': '',
        'x': 110,
        'y': 95,
      }),
      true,
      reason: l.error,
    );
    final project = l.focus!;
    expect(l.project(project), true);
    expect(
      l.spaceLinks.any((e) => e['from'] == subject && e['to'] == project),
      true,
    );
    expect(
      await l.send('edit', {
        'id': project,
        'name': '课堂项目',
        'note': '',
        'spaceRole': 'subject',
        'subjects': [],
      }),
      true,
    );
    expect(l.spaceLinks.any((e) => e['to'] == project), false);
    expect(l.project(project), false);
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
          for (final k in ['数学', '物理', '导数', '速度', '定位'])
            k: {
              'name': k,
              'note': '',
              'history': [],
              'folded': false,
              'aliases': [],
              if (k == '定位') 'spaceRole': 'project',
              if (k == '数学' || k == '物理' || k == '定位')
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
    final center = t.getCenter(find.text('定位'));
    expect((center - t.getCenter(find.text('数学'))).distance, greaterThan(90));
    expect(find.text('项目 · 0 个节点'), findsOneWidget);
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
    await tap('黑夜模式');
    await tap('鸢紫');
    expect(Theme.of(t.element(find.text('黑夜模式'))).brightness, Brightness.dark);
    expect(w.palette, 2);
    await tap('白天模式');
    expect(Theme.of(t.element(find.text('白天模式'))).brightness, Brightness.light);
    await tap('恢复默认主题');
    expect(w.appearance, 'system');
    await tap('显示早期基础知识');
    expect(w.showBasics, true);
  });
}
