part of 'main.dart';

/// Use source numbers only. URLs never come from generated course JSON.
List<Data> readSources(Data result, String purpose) {
  final sources = <Data>[];
  for (final block in result['content'] as List? ?? []) {
    if (block['type'] != 'text' || block['text'] is! String) continue;
    for (final item in (block['text'] as String).split(
      RegExp(r'(?=^Title: )', multiLine: true),
    )) {
      final title = RegExp(
        r'^Title:\s*([^\r\n]+)',
        multiLine: true,
      ).firstMatch(item)?[1];
      final url = RegExp(
        r'^URL:\s*(https?://\S+)',
        multiLine: true,
      ).firstMatch(item)?[1];
      if (title == null || url == null) continue;
      final uri = Uri.tryParse(url);
      if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) continue;
      sources.add({
        'title': clipText(title, 140),
        'url': url,
        'purpose': purpose,
        'excerpt': clipText(
          item
              .replaceFirst(title, '')
              .replaceFirst(url, '')
              .replaceFirst(RegExp(r'^[\s\S]*?URL:\s*'), '')
              .trim(),
          purpose == '教材目录' ? 24000 : 700,
        ),
      });
    }
  }
  return sources;
}

class CourseSearch {
  RemoteMcp? _session;
  void close() {
    _session?.close();
  }

  Future<List<Data>> collect(
    String topic,
    String book,
    ValueChanged<String> progress,
  ) async {
    final found = <String, Data>{};
    final m = _session = RemoteMcp(SearchService.exa);
    try {
      final tools = await m.discover();
      if (!tools.any((t) => t['name'] == 'web_search_exa')) {
        throw const FormatException('Exa 未开放课程检索工具。');
      }
      if (book.isNotEmpty) {
        progress('正在检索教材目录与版本…');
        final result = await m.call('web_search_exa', {
          'query': '$book 出版社 目录 ISBN',
          'numResults': 7,
          'objective': '查找该教材对应版本的完整章节目录，优先出版社、教材采选平台。',
        });
        final candidates = readSources(result, '教材目录');
        final verified = <Data>[];
        int attempts = 0;
        for (final s in candidates) {
          final uri = Uri.parse(s['url']);
          if (uri.scheme == 'https' &&
              RegExp(r'^[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$').hasMatch(uri.host) &&
              !uri.hasPort &&
              tools.any((t) => t['name'] == 'web_fetch_exa') &&
              attempts++ < 3) {
            progress('正在读取 ${uri.host} 的教材页…');
            try {
              final page = await m.call('web_fetch_exa', {
                'urls': [s['url']],
              });
              final body = [
                for (final part in page['content'] as List)
                  if (part['type'] == 'text') part['text'],
              ].join('\n');
              if (body.length > (s['excerpt'] as String).length) {
                s['excerpt'] = clipText(body, 24000);
              }
            } catch (_) {}
          }
          final raw = '${s["title"]}\n${s["excerpt"]}';
          if (matchesBook(book, raw) &&
              chapterMark.allMatches(compactBook(raw)).length >= 2) {
            verified.add(s);
          }
        }
        int score(Data s) => chapterMark
            .allMatches(compactBook(s['excerpt']))
            .map((m) => m[0])
            .toSet()
            .length;
        verified.sort((a, b) => score(b).compareTo(score(a)));
        return verified.take(1).toList();
      }
      for (final (type, q, goal) in [
        (
          '大纲',
          '课程教学大纲 先修知识 章节安排 syllabus university course outline',
          '优先高校、出版社和公开课的目录及学习次序，排除广告及转载',
        ),
        (
          '资料',
          '教材章节 例题 习题 解答 公开课 lecture notes problem sets',
          '优先有具体知识点和配套练习的公开讲义、教材与实验项目',
        ),
      ]) {
        progress('正在通过 MCP 查找课程$type…');
        try {
          final result = await m.call('web_search_exa', {
            'query': '$topic $book $q'.trim(),
            'objective': goal,
            'numResults': 5,
          });
          for (final s in readSources(result, type).take(5)) {
            found.putIfAbsent(s['url'], () => s);
          }
        } catch (_) {
          if (type == '资料' && found.isEmpty) rethrow;
        }
      }
      if (found.isEmpty) {
        throw const FormatException('未找到可核对的课程链接，请更换关键词或选择仅用本地资料。');
      }
      return found.values.toList();
    } finally {
      close();
    }
  }
}

Widget sourceLink(BuildContext context, Data source) => source['url'] == null
    ? Text(source['title'])
    : TextButton.icon(
        icon: const Icon(Icons.open_in_new, size: 16),
        onPressed: () async {
          final uri = Uri.tryParse(source['url']);
          if (uri == null ||
              !['https', 'http'].contains(uri.scheme) ||
              uri.host.isEmpty ||
              uri.userInfo.isNotEmpty) {
            return;
          }
          try {
            if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
              return;
            }
          } catch (_) {}
          await Clipboard.setData(ClipboardData(text: uri.toString()));
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('无法直接打开，已复制网址')));
          }
        },
        label: Text(
          '${source["title"]}  ·  ${Uri.parse(source["url"]).host}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      );
