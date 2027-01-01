import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:metatutor/main.dart';
import 'package:metatutor/workspace.dart';
import 'package:metatutor/library.dart';

void main() {
  test('单题问答和十题试卷混存时可以读取、保存和恢复备份', () {
    final dir = Directory.systemTemp.createTempSync('mt_mixed');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/state.json');
    final w = Workspace(file);
    final legacy = {
      'cid': 'chat1',
      'question': '什么是速度？',
      'answer': '位移随时间的变化率',
    };
    w.quizzes.addAll([
      {
        'node': 'x',
        'plan': 'p',
        'index': 0,
        'title': '速度',
        'items': List.generate(
          10,
          (i) => {
            'question': '题$i',
            'options': ['甲', '乙', '丙', '丁'],
            'answer': 0,
            'explanation': '解析',
          },
        ),
        'picks': List.filled(10, 0),
        'score': 100,
      },
      legacy,
    ]);
    w.save();
    final loaded = Workspace(file)..load();
    expect(loaded.blocked, isFalse);
    expect(loaded.quizzes.last, legacy);
    expect(recentPractice(loaded, 'x'), hasLength(1));
    loaded.save();
    expect((Workspace(file)..load()).quizzes, w.quizzes);
    expect(loaded.recover(backup: true)?.quizzes, w.quizzes);
  });
  test('中断写入后优先恢复完整新版本，损坏则回退且保留备份', () {
    final d = Directory.systemTemp.createTempSync('mt_prepared');
    addTearDown(() => d.deleteSync(recursive: true));
    final f = File('${d.path}/state.json');
    final backup = File('${f.path}.bak');
    final pending = File('${f.path}.new');
    Workspace(backup)
      ..grade = '高三'
      ..save();
    Workspace(pending)
      ..grade = '大一'
      ..save();
    expect((Workspace(f)..load()).grade, '大一');
    f.deleteSync();
    pending.writeAsStringSync('{');
    expect((Workspace(f)..load()).grade, '高三');
    expect(backup.existsSync(), isTrue);
  });
  test('损坏试卷不能在打开页面时触发越界，也不能覆盖原件', () {
    final d = Directory.systemTemp.createTempSync('mt_corrupt');
    addTearDown(() => d.deleteSync(recursive: true));
    final f = File('${d.path}/state.json');
    final w = Workspace(f);
    w.quizzes.add({'items': [], 'picks': []});
    w.save();
    final original = f.readAsStringSync();
    final broken = Workspace(f)..load();
    expect(broken.blocked, isTrue);
    broken.save();
    expect(f.readAsStringSync(), original);
  });
  test('首次读取失败后重试仍带年级信息，成功后不重复初始化', () async {
    final requests = <Data>[];
    final l = Library((r) async {
      requests.add(r);
      if (requests.length == 1) return {'error': '暂时不可用'};
      return {'nodes': <String, Data>{}};
    });
    await l.initialize({'grade': '大一'});
    await l.send('read');
    await l.send('read');
    expect(requests.map((r) => r['grade']), ['大一', '大一', null]);
  });
  test('成绩提交失败不丢失，重试和撤销使用同一个编号', () async {
    final requests = <Data>[];
    final w = Workspace();
    final l = Library((r) async {
      requests.add(r);
      if (requests.length == 1) return {'error': '暂时不可用'};
      return {'nodes': <String, Data>{}};
    });
    final p = <String, dynamic>{'attempt': '702', 'score': 80, 'node': 'x'};
    expect(await saveGrade(w, l, p), false);
    expect(p['inFlight'], isNull);
    expect(await saveGrade(w, l, p), true);
    expect(p['synced'], true);
    p['withdrawn'] = true;
    expect(await saveGrade(w, l, p), true);
    expect(requests.last['op'], 'withdrawGrade');
    expect(requests.every((r) => r['attempt'] == '702'), true);
  });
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
