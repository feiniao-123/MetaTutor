import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:metatutor/main.dart';
import 'package:metatutor/workspace.dart';
import 'package:metatutor/library.dart';

void main() {
  test('原文节选不会串入下一章或另一页', () {
    final snippets = sectionEvidence(
      '第13章 气体动理论\n温度\n第14章 热力学第一定律\n功和内能\n[PDF页30]\n其他内容',
      ['第13章 气体动理论', '第14章 热力学第一定律'],
    );
    expect(snippets.values.first, '第13章 气体动理论\n温度');
    expect(snippets.values.last, '第14章 热力学第一定律\n功和内能');
  });

  test('恢复备份且保留原件', () {
    final dir = Directory.systemTemp.createTempSync('mt_recover');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/state.json');
    Workspace(f)
      ..grade = '大一'
      ..save()
      ..save();
    f.writeAsStringSync('{');
    final w = Workspace(f)..load();
    expect(w.blocked, isTrue);
    expect(w.recover(backup: true)?.grade, '大一');
    expect(
      dir.listSync().where((f) => f.path.contains('.damaged-')),
      hasLength(1),
    );
  });
  test('重规划、合并、恢复保留两边的节点试卷和版本', () {
    final w = Workspace();
    w.replacePlan('a', {'id': 'a1'});
    w.replacePlan('a', {'id': 'a2'});
    w.replacePlan('b', {'id': 'b1'});
    w.quizzes.add({'node': 'a'});
    expect(
      w.reconcile({
        'b': {
          'aliases': ['a'],
        },
      }),
      isTrue,
    );
    expect(w.archived('b'), hasLength(2));
    expect(w.quizzes.first['node'], 'b');
    w.reconcile({'a': {}, 'b': {}});
    expect(w.plans['a']['id'], 'a2');
    expect(w.archived('a').first['id'], 'a1');
    expect(w.quizzes.first['node'], 'a');
  });
  test('本节错题与笔记进入讲解，撤销后不再引用', () {
    final w = Workspace();
    final l = Library((_) async => {})
      ..data = {
        'nodes': <String, Data>{
          'a': {'note': '旧笔记', 'name': '加权'},
          'b': {'name': '波动'},
        },
      };
    w.quizzes.add({
      'node': 'a',
      'score': 0,
      'title': '权重',
      'picks': [1],
      'items': [
        {
          'question': '更信谁',
          'answer': 0,
          'options': ['预测', '测量'],
        },
      ],
    });
    Data input() => teachingContext(l, 'a', workspace: w, includeNote: true);
    expect(input().toString(), contains('误选'));
    expect(recentPractice(w, 'b'), isEmpty);
    l.nodes['a']!['note'] = '更正内容';
    expect(input()['笔记摘录'], '更正内容');
    w.quizzes.first['withdrawn'] = true;
    expect(input()['近期练习'], isEmpty);
  });
}
