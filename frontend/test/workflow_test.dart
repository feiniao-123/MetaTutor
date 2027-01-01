import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:metatutor/main.dart';
import 'package:metatutor/library.dart';
import 'package:metatutor/workspace.dart';
import 'package:metatutor/provider.dart';

class Tutor extends ProviderConfig {
  Tutor() : super('https://example.com/v1', 'sample', 'fake');
  String sent = '';
  Completer<void>? wait;
  @override
  Stream<String> ask(
    HttpClient http,
    List<Map<String, String>> history,
    String topic,
  ) async* {
    final hold = wait;
    if (hold != null) await hold.future;
    sent = history.last['content']!;
    if (topic.contains('前置讲解')) {
      yield '{"steps":[]}';
    } else if (topic.contains('自学路线')) {
      yield jsonEncode({
        'steps': [
          for (int i = 0; i < 12; i++)
            {
              'phase': '阶段${i ~/ 3}',
              'title': '内容$i',
              'goal': '目标',
              'reading': '教材',
              'task': '实验',
              'check': '标准',
              'minutes': 15,
            },
        ],
      });
    } else if (topic.contains('盲审试卷')) {
      final items = jsonDecode(sent) as List;
      yield jsonEncode({
        'answers': [for (final q in items) (q['options'] as List).indexOf('甲')],
      });
    } else if (topic.contains('命题和审题')) {
      yield jsonEncode({
        'items': [
          for (int i = 0; i < 10; i++)
            {
              'question': '测试题$i',
              'options': ['甲', '乙', '丙', '丁'],
              'answer': 0,
              'explanation': '解析',
            },
        ],
      });
    } else if (topic.contains('课程知识编辑')) {
      yield '{"items":[{"name":"压强","summary":"单位面积压力","why":"引申"}]}';
    } else {
      yield '解答';
    }
  }
}

void main() {
  testWidgets('按空间确认候选，跳过不写图谱，切换节点隔离聊天', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1320, 900);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final w = Workspace()
      ..grade = '大一'
      ..node = 'a';
    final approvals = <Data>[];
    final lib = Library((r) async {
      if (r['op'] == 'approve') approvals.add(r);
      return {
        'rev': 1,
        'nodes': <String, Data>{
          for (final k in ['力学', 'a', 'b'])
            k: {
              'name': k,
              'aliases': [],
              'note': '',
              'folded': false,
              'history': [],
              if (k == '力学') 'kind': 'space' else 'space': '力学',
            },
        },
        'edges': <Data>[],
      };
    });
    await t.pumpWidget(MainApp(w, library: lib, config: Tutor()));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      final item = find.text(label).last;
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await tap('导师答疑');
    Future<void> ask() async {
      await t.enterText(find.byType(TextField).last, '请解释压强');
      await t.tap(find.byTooltip('发送'));
      await t.pumpAndSettle();
      expect(find.text('确认加入'), findsOneWidget);
    }

    await ask();
    await tap('全部跳过');
    expect(approvals, isEmpty);
    await ask();
    await tap('确认加入');
    expect(approvals.single['id'], 'a');
    expect(approvals.single['approved'].single['name'], '压强');
    await tap('b');
    expect(w.node, 'b');
    expect(find.text('请解释压强'), findsNothing);
    await t.tap(find.text('a').first);
    await t.pumpAndSettle();
    expect(w.node, 'a');
    expect(find.text('请解释压强'), findsWidgets);
  });
  test('拒绝不足十题或选项重复的试卷', () {
    expect(() => validate(examination, {'items': []}), throwsFormatException);
    expect(
      () => validate(examination, {
        'items': [
          for (int i = 0; i < 10; i++)
            {
              'question': '题$i',
              'options': ['a', 'a', 'c', 'd'],
              'answer': 0,
              'explanation': '解析',
            },
        ],
      }),
      throwsFormatException,
    );
  });
  testWidgets('从问答和对应笔记出题，图谱拖线无弹窗', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 900);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final w = Workspace()
      ..grade = '大一'
      ..webSearch = false;
    final row = w.newChat(2);
    row['title'] = '我的疑问';
    row['messages'] = [
      {'role': 'user', 'content': '质量如何计算'},
    ];
    Data? request;
    final grades = <Data>[];
    final lib = Library((r) async {
      request = r;
      if (r['op'] == 'grade') {
        grades.add(r);
        if (grades.length == 1) return {'error': '写入暂不可用'};
      }
      return {
        'rev': 1,
        'nodes': <String, Data>{
          for (final k in ['甲节点', '乙节点'])
            k: {
              'name': k,
              'aliases': [],
              'note': '密度与体积',
              'folded': false,
              'history': [],
            },
        },
        'tasks': [null, null, '甲节点', null, null],
        'dialogs': {
          row['id']: ['甲节点'],
        },
        'edges': <Data>[],
      };
    });
    final config = Tutor();
    await t.pumpWidget(MainApp(w, library: lib, config: config));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.ensureVisible(find.text(label).last);
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    await tap('学习路径');
    Future<void> stop(String begin, String stop, {String? confirm}) async {
      final delayed = config.wait = Completer<void>();
      if (confirm != null) await tap(begin);
      final target = find.text(confirm ?? begin).last;
      await t.ensureVisible(target);
      await t.tap(target);
      await t.pump();
      await t.pump(const Duration(milliseconds: 550));
      await t.pump();
      expect(w.jobs.value, isNotEmpty);
      await tap(stop);
      expect(w.jobs.value, isEmpty);
      config.wait = null;
      delayed.complete();
      await t.pumpAndSettle();
    }

    await stop('生成学习路径', '停止规划', confirm: '生成路径');
    expect(w.plan, isNull);
    await tap('生成学习路径');
    await tap('生成路径');
    expect(config.sent, isNot(contains('质量如何计算')));
    expect(config.sent, isNot(contains('密度与体积')));
    expect(config.sent, contains('学习主题'));
    await tap('本节练习 · 10 题');
    await stop('生成本节十道单选题', '停止命题');
    expect(w.quizzes, isEmpty);
    await tap('生成本节十道单选题');
    expect(find.byType(AlertDialog), findsNothing);
    expect(w.quizzes.single['items'], hasLength(10));
    expect(find.text('解析'), findsNothing);
    for (int i = 0; i < 10; i++) {
      final opt = find.byIcon(Icons.radio_button_unchecked).at(i * 3);
      await t.ensureVisible(opt);
      await t.pumpAndSettle();
      await t.tap(opt);
      await t.pumpAndSettle();
    }
    await tap('统一交卷 · 10 / 10');
    await tap('交卷');
    expect(w.quizzes.single['score'], isNotNull);
    expect(request!['op'], 'grade');
    expect(w.quizzes.single['synced'], isNot(true));
    await lib.send('read');
    await t.pumpAndSettle();
    expect(w.quizzes.single['synced'], true);
    expect(grades, hasLength(2));
    expect(grades.first['attempt'], grades.last['attempt']);
    await lib.send('read');
    await t.pumpAndSettle();
    expect(grades, hasLength(2));
    expect(recentPractice(w, w.node!), isNotEmpty);
    await tap('知识图谱');
    final a = t.getCenter(find.text('甲节点')) - const Offset(0, 44);
    final b = t.getCenter(find.text('乙节点')) - const Offset(0, 44);
    await t.dragFrom(a, b - a);
    await t.pumpAndSettle();
    expect(request!['op'], 'link');
    expect(request!['id'], '甲节点');
    expect(request!['target'], '乙节点');
    expect(find.byType(AlertDialog), findsNothing);
  });
}
