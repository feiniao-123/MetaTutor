import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:metatutor/main.dart';
import 'package:metatutor/provider.dart';

class Reader extends ProviderConfig {
  Reader() : super('https://example.org', 'test', 'fake');
  int calls = 0;
  @override
  Stream<String> ask(
    HttpClient http,
    List<Map<String, String>> history,
    String topic,
  ) async* {
    calls++;
    final payload = history.last['content']!;
    expect(payload, contains('热力学第一定律'));
    expect(payload, contains('自定义节选'));
    if (topic.contains('目录校对员')) {
      yield jsonEncode({
        'chapters': ['第14章 热力学第一定律', '第15章 热力学第二定律'],
      });
    } else {
      expect(payload, contains('章节表'));
      yield jsonEncode({
        'steps': [
          for (final i in (calls == 2 ? [2] : [1, 2]))
            {
              'chapter': i,
              'title': '计算$i',
              'goal': '判断',
              'task': '实验',
              'check': '标准',
              'minutes': 15,
            },
        ],
      });
    }
  }
}

void main() {
  test('首个页面的章名不符时改读第二页，规划只保留通过核验的页面', () async {
    final reader = Reader();
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final sources = <Map<String, dynamic>>[
      {'title': '错版', 'excerpt': '第14章 热力学第一定律\n第15章 不匹配\n自定义节选'},
      {'title': '匹配', 'excerpt': '第14章 热力学第一定律\n第15章 热力学第二定律\n自定义节选'},
    ];
    final result = await selectIndex(reader, http, sources, '教材');
    expect(reader.calls, 3);
    expect(result.last, '第15章 热力学第二定律');
    expect(sources.single['title'], '匹配');
  });

  test('网络练习允许 IPv4 地址，继续拒绝虚构小节号', () {
    List<Map<String, dynamic>> bind(String task) => bindChapters(
      {
        'steps': [
          {
            'chapter': 1,
            'goal': '测试',
            'title': '地址',
            'task': task,
            'check': '标准',
            'minutes': 10,
          },
        ],
      },
      ['第1章 网络层'],
      true,
    );
    expect(bind('计算 192.0.2.4/24 对应的网络前缀'), hasLength(1));
    expect(() => bind('阅读 2.1.3'), throwsFormatException);
  });

  test('同一本教材切换节点不改变请求，资料模式也忽略节点名', () {
    Map payload(String topic, String book, bool local) => planInput(
      topic: topic,
      book: book,
      goal: '复习',
      schedule: '30 分钟',
      hasMaterial: local,
    );
    expect(payload('物理', '测试书', false), payload('历史', '测试书', false));
    expect(payload('物理', '', true), payload('历史', '', true));
    expect(payload('物理', '', false)['学习主题'], '物理');
    expect(
      payload('物理', '测试书', false).keys,
      unorderedEquals(['教材', '学习目标', '基础和时间']),
    );
  });
  test('检索支持作者、连续书名、版次和分册，保留编程类书名', () {
    expect(matchesBook('林老师主编的编译原理下册第2版', '编译原理（第二版） 下册 林'), true);
    expect(matchesBook('林老师主编的编译原理下册第2版', '编译原理（第3版） 下册 林'), false);
    expect(bookQuery('编程实践'), '编程实践');
  });
  test('完整模式拒绝断章、标题截短；允许明确选学节选', () {
    const text = '第13章 气体动理论\n第15章 热力学第二定律';
    final obj = {'chapters': text.split('\n')};
    expect(() => checkIndex(obj, text), throwsFormatException);
    expect(
      () => checkIndex(
        {
          'chapters': ['第13章 气', '第15章 热'],
        },
        text,
        full: false,
      ),
      throwsFormatException,
    );
    expect(checkIndex(obj, text, full: false), hasLength(2));
  });
  test('算术验算拦截错误答案和等值选项', () {
    final q = {
      'question': '2+1=?',
      'answer': 0,
      'options': ['3', '4', '5', '6'],
    };
    expect(verifyArithmetic(q), isTrue);
    expect(() => verifyArithmetic({...q, 'answer': 1}), throwsFormatException);
    expect(
      () => verifyArithmetic({
        ...q,
        'options': ['3', '3.0', '4', '5'],
      }),
      throwsFormatException,
    );
  });
  test('模型两次看到教材，漏章需重新规划，路径绑定原书章名', () async {
    final reader = Reader();
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final source = {'excerpt': '第14章 热力学第一定律\n第15章 热力学第二定律\n自定义节选'};
    final chapters = await readIndex(reader, http, source, '教材');
    final steps = await generate(reader, http, planning, {
      '检索来源': [source],
      '覆盖全部': true,
      '章节表': <String, String>{'1': chapters.first, '2': chapters.last},
    });
    expect(reader.calls, 3);
    expect(steps.first['phase'], '热力学第一定律');
    expect(steps.last['reading'], '第15章 热力学第二定律');
  });
}
