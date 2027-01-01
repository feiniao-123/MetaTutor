import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:metatutor/main.dart' as app;
import 'package:metatutor/provider.dart';

// Opt-in Windows end-to-end test. Arguments are public book queries.
Future<void> main(List<String> books) async {
  WidgetsFlutterBinding.ensureInitialized();
  final log = File('books-live.log')..writeAsStringSync('');
  void record(String s) =>
      log.writeAsStringSync('$s\n', mode: FileMode.append, flush: true);
  final http = HttpClient();
  var failed = false;
  try {
    final model = await ProviderConfig.load(
      File('${Platform.environment["LOCALAPPDATA"]}/MetaTutor/provider.dat'),
    );
    if (model == null || books.isEmpty) throw StateError('settings');
    for (final book in books) {
      record('START $book');
      try {
        final sources = await app.CourseSearch().collect('', book, record);
        final chapters = await app.selectIndex(
          model,
          http,
          sources,
          book,
          progress: record,
        );
        final source = sources.first;
        record('MCP ${source["url"]}  ${source["title"]}');

        record('AI ${chapters.join(" | ")}');
        final steps = await app.generate(model, http, app.planning, {
          ...app.planInput(
            topic: '',
            book: book,
            goal: '按目录复习，每章一项精练任务',
            schedule: '',
          ),
          '检索来源': [
            {...source, '编号': 1},
          ],
          '章节表': <String, String>{
            for (final (i, h) in chapters.indexed) '${i + 1}': h,
          },
          '覆盖全部': true,
        });
        if (steps.map((s) => s['reading']).toSet().join('|') !=
            chapters.join('|')) {
          throw StateError('coverage');
        }
        record(
          'PASS ${chapters.length} chapters ${steps.length} tasks: ${steps.map((s) => s["title"]).join(" / ")}',
        );
      } catch (e) {
        failed = true;
        record(
          'FAIL ${e.runtimeType} ${e is FormatException && e.source == null ? e.message : ""}',
        );
      }
    }
  } catch (e) {
    failed = true;
    record('ERROR ${e.runtimeType}');
  } finally {
    http.close(force: true);
  }
  exit(failed ? 1 : 0);
}
