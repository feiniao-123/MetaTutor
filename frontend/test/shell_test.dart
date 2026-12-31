import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:metatutor/main.dart';
import 'package:metatutor/library.dart';
import 'package:metatutor/workspace.dart';

import 'package:metatutor/provider.dart';

const config = ProviderConfig('https://example.com/v1', 'test', 'sample');
void main() {
  testWidgets('首次进入要配置 API', (t) async {
    await t.pumpWidget(
      MainApp(
        Workspace(),
        library: Library((_) async => {'nodes': <String, Data>{}}),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('保存并进入'), findsOneWidget);
    await t.tap(find.text('保存并进入'));
    await t.pumpAndSettle();
    expect(find.textContaining('请输入 HTTPS'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), config.url);
    await t.enterText(find.byType(TextField).at(1), config.model);
    await t.enterText(find.byType(TextField).at(2), config.key);
    await t.tap(find.text('保存并进入'));
    await t.pumpAndSettle();
    await t.tap(find.text('大一'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('建立图谱并进入'));
    await t.tap(find.text('建立图谱并进入'));
    await t.pumpAndSettle();
    expect(find.text('学习工作台'), findsOneWidget);
  });
  test('重启后恢复任务、偏好和本地记录', () {
    final dir = Directory.systemTemp.createTempSync('shell_test');
    final f = File('${dir.path}/state.json');
    final w = Workspace(f);
    w.notes[2] = '加权';
    w.answers[2] = '10.5';
    w.questions[2] = ['为什么'];
    w.drafts[2] = '草稿';
    w.toggle(2);
    w.newChat(1)['draft'] = '会话草稿';
    w.save();
    final restored = Workspace(f)..load();
    expect(restored.next, 3);
    expect(restored.chats.single['draft'], '会话草稿');
    expect(restored.notes[2], '加权');
    expect(restored.questions[2], ['为什么']);
    expect(restored.drafts[2], '草稿');
    expect(restored.answers[2], '10.5');
    f.deleteSync();
    File('${f.path}.bak').deleteSync();
    dir.deleteSync();
  });
  for (final width in [1280.0, 800.0, 380.0]) {
    testWidgets('工作台与任务切换 $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 840);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final w = Workspace()..grade = '大一';
      final lib = Library(
        (req) async => <String, dynamic>{
          'nodes': <String, Data>{
            'weight': {
              'name': '加权平均',
              'x': 110,
              'y': 100,
              'aliases': [],
              'folded': false,
              'history': [],
              'note': req['note'] ?? '',
            },
          },
          'tasks': [null, null, 'weight', null, null],
          'edges': <Data>[],
          'rev': 1,
        },
      );
      await t.pumpWidget(MainApp(w, library: lib, config: config));
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        final item = find.text(label).last;
        await t.ensureVisible(item);
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await tap('导师答疑');
      await t.enterText(find.byType(TextField).last, '测试问题');
      await t.pumpAndSettle();
      if (width == 1280) {
        await t.tap(find.byIcon(Icons.edit_square));
      } else {
        await t.tap(find.byTooltip('新对话'));
      }
      await t.pumpAndSettle();
      expect(find.text('测试问题'), findsNothing);
      expect(w.chats.last['draft'], '测试问题');
      await t.tap(find.byTooltip('个人笔记'));
      await t.pumpAndSettle();
      await tap('加权平均');
      await tap('更新节点');
      await t.enterText(find.byType(TextFormField).last, '笔记');
      await tap('保存');
      expect(lib.note(2), '笔记');
      if (width == 1280) {
        await tap('学习路径');
        expect(find.text('生成学习路径'), findsOneWidget);
        await tap('专项练习');
        expect(find.text('前往学习路径'), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    });
  }
}
