import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:metatutor/main.dart' as app;
import 'package:metatutor/provider.dart';

// Explicit, opt-in smoke test. Uses only synthetic data. Logs no prompt, key or response.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final out = File('tutor-smoke.log');
  out.writeAsStringSync('starting\n');
  final client = HttpClient();
  var step = 'settings';
  try {
    final c = (await ProviderConfig.load(
      File('${Platform.environment["LOCALAPPDATA"]}/MetaTutor/provider.dat'),
    ))!;
    step = 'review';
    final revised = await app.reviewExplanation(
      c,
      client,
      {
        '已验证起点': ['频率'],
        '年级背景': '大一',
      },
      '量子是什么，用光说明即可。',
      '量子能级由薛定谔方程求出。',
    );
    out.writeAsStringSync(
      'revised=${revised != null && revised.isNotEmpty}, containsLight=${revised?.contains("光")}, containsAdvancedTerm=${revised?.contains("薛定谔")}\n',
      mode: FileMode.append,
    );
    step = 'index';
    final book = args.join(' ').trim();
    if (book.isEmpty) throw ArgumentError('请传入教材书名、作者和版本');
    final sources = await app.CourseSearch().collect('', book, (_) {});
    final chapters = await app.selectIndex(c, client, sources, book);
    final source = sources.single;
    out.writeAsStringSync(
      'chapters=${chapters.length}\n',
      mode: FileMode.append,
    );
    step = 'plan';
    final steps = await app.generate(c, client, app.planning, {
      '检索来源': [source],
      '章节表': <String, String>{
        for (final (i, h) in chapters.indexed) '${i + 1}': h,
      },
      '覆盖全部': true,
      '学习目标': '大一复习，每章安排一个精练任务。',
    });
    out.writeAsStringSync(
      'steps=${steps.length}, phases=${steps.map((s) => s["phase"]).toSet().length}\n',
      mode: FileMode.append,
    );
    step = 'quiz';
    final quiz = await app.generate(c, client, app.examination, {
      '本节': steps.first,
      '年级': '大一',
    });
    out.writeAsStringSync('checked=${quiz.length}\n', mode: FileMode.append);
  } catch (e) {
    out.writeAsStringSync(
      'failed step=$step type=${e.runtimeType} \n',
      mode: FileMode.append,
    );
    exit(1);
  } finally {
    client.close(force: true);
  }
  exit(0);
}
