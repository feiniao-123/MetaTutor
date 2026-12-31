import 'dart:io';

import 'package:metatutor/remote.dart';

Future<void> main() async {
  final m = RemoteMcp(SearchService.exa);
  try {
    final list = await m.discover();
    for (final t in list) {
      stdout.writeln([
        t['name'],
        t['inputSchema']['properties']['query'],
        t['inputSchema']['properties']['objective'],
      ]);
    }
    final result = await m.call('web_search_exa', {
      'query': 'MIT OCW quantum physics course syllabus',
      'numResults': 3,
    });
    stdout.writeln(result.keys);
    final content = result['content'] as List;
    for (final e in content.take(3)) {
      stdout.writeln(e.keys);
      stdout.writeln(
        (e['text'] as String)
            .split('\n')
            .where((line) => line.contains('http') || line.contains('Title:'))
            .take(4)
            .map((line) => line.substring(0, line.length.clamp(0, 135)))
            .join('\n'),
      );
    }
  } finally {
    m.close();
  }
}
