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
