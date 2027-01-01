import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_math_fork/flutter_math.dart' as tex;
import 'package:metatutor/main.dart';
import 'package:metatutor/library.dart';

void main() {
  test('前置逐层回溯，避开普通关联、循环关系和无关的折叠项', () {
    final lib = Library((r) async => {})
      ..data = {
        'nodes': <String, Data>{
          for (final n in ['甲', '乙', '丙', '丁', '戊'])
            n: {
              'name': n,
              'prior': true,
              'note': '',
              'status': 'unseen',
              'foundation': true,
              if (n == '乙') 'review': true,
            },
        },
        'edges': <Data>[
          {'from': '甲', 'to': '乙', 'type': 'requires'},
          {'from': '乙', 'to': '丙', 'type': 'bridge', 'reason': '递进知识'},
          {'from': '丙', 'to': '甲', 'type': 'bridge', 'reason': '递进知识'},
          {'from': '丁', 'to': '乙', 'type': 'bridge', 'reason': '答疑拓展'},
        ],
      };
    expect(lib.prerequisites('丙'), ['乙', '甲']);
    final ctx = teachingContext(lib, '丙');
    expect(ctx['年级推定起点'], contains('甲'));
    for (final k in ['乙', '丁', '戊']) {
      expect(ctx['年级推定起点'], isNot(contains(k)));
    }
    expect(ctx['非起点（未验证或需补习）'], contains('乙'));
  });
  testWidgets('量子答疑渲染行间、行内、双重转义公式，保留代码字面量', (t) async {
    const body = r'''频率为 \(f\) 的光，一份能量是
\[
E=hf,
\]
两个光子携带 \\(2hf\\) 的能量。
$$\frac{h}{2}$$ 和 $x^2$。 `E=hf`''';
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: TeachingText(body))),
    );
    await t.pumpAndSettle();
    expect(find.byType(tex.Math), findsNWidgets(5));
    expect(t.takeException(), isNull);
  });
  test('禁止用目录外的名词直接当作讲解起点，禁止提前引用后续概念', () {
    final basis = <String, dynamic>{
      '已验证起点': ['变化率'],
      '年级推定起点': <String>[],
    };
    final first = {'base': '变化率', 'name': '状态演化', 'explain': '从变化率认识状态演化'};
    final second = {
      'base': '状态演化',
      'name': '薛定谔方程',
      'explain': '描述量子状态演化的薛定谔方程',
    };
    expect(
      checkScaffold({
        'steps': [first, second],
      }, basis),
      hasLength(2),
    );
    expect(
      () => checkScaffold({
        'steps': [second],
      }, basis),
      throwsFormatException,
    );
    expect(
      () => checkScaffold({
        'steps': [
          {...first, 'explain': '利用薛定谔方程'},
          second,
        ],
      }, basis),
      throwsFormatException,
    );
  });
  test('平面隐藏交叉和穿过节点的线，保留数据', () {
    const points = {
      'a': Offset(0, 0),
      'b': Offset(238, 0),
      'c': Offset(0, 196),
      'd': Offset(238, 196),
      'e': Offset(476, 0),
    };
    final edges = <Data>[
      {'from': 'a', 'to': 'd'},
      {'from': 'b', 'to': 'c'},
      {'from': 'a', 'to': 'e'},
    ];
    expect(planarEdges(points, edges, 'a'), [edges.first]);
    expect(edges, hasLength(3));
  });
  test('只保留检索到的公开资料和章节线索', () {
    final refs = readSources({
      'content': [
        {
          'type': 'text',
          'text': 'Title: 教材\nURL: https://example.org/unit\n极限\nTitle: 无效\nURL: file:///x\nTitle: 公开课\nURL: https://example.org/s\n导数',
        },
      ],
    }, '大纲');
    expect(refs, hasLength(2));
    expect(refs.first['excerpt'], contains('极限'));
  });
  test('路径允许只有两个小节', () {
    expect(
      () => validate(planning, {
        'steps': [
          for (int i = 1; i <= 2; i++)
            {
              'title': '主题$i',
              'phase': '阶段$i',
              'task': '计算',
              'goal': '掌握',
              'reading': '讲义',
              'check': '完成',
              'minutes': 30,
            },
        ],
      }),
      returnsNormally,
    );
  });
  test('教材章名可追溯，拒绝错版、虚构和漏章', () {
    final book = <String, dynamic>{'excerpt': '示例\n第13章 气体动理论\n第14章 热力学第一定律'};
    expect(matchesBook('示例 第1版', '示例 第2版'), false);
    final chapters = (book['excerpt'] as String).split('\n').skip(1).toList();
    expect(checkIndex({'chapters': chapters}, book['excerpt']), hasLength(2));
    expect(
      () => checkIndex({
        'chapters': ['第13章 力学'],
      }, book['excerpt']),
      throwsFormatException,
    );
    expect(
      () => bindChapters({'steps': []}, chapters, true),
      throwsFormatException,
    );
    expect(routePoints(1).single.dy.isFinite, isTrue);
    expect(routePoints(11).toSet(), hasLength(11));
    expect(shortHeading(chapters.first), '气体动理论');
  });
}
