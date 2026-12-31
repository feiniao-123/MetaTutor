part of 'main.dart';

/// Parse delimiters outside code spans. Normalize doubled escapes only on
/// delimiters so matrix line breaks and literal backslashes remain intact.
class TeachingText extends StatelessWidget {
  final String source;
  final bool selectable, streaming;
  const TeachingText(
    this.source, {
    super.key,
    this.selectable = true,
    this.streaming = false,
  });
  static final _token = RegExp(
    r'```[\s\S]*?```|`[^`\n]+`|\\\[([\s\S]*?)\\\]|\\\(([\s\S]*?)\\\)|\$\$([\s\S]*?)\$\$|(?<!\\)\$([^\n$]+?)\$|\*\*([^*\n]+)\*\*',
  );
  @override
  Widget build(BuildContext context) {
    final text = source.replaceAllMapped(
      RegExp(r'\\\\([\[\]\(\)])'),
      (m) => '\\${m[1]}',
    );
    final parts = <Widget>[];
    final spans = <InlineSpan>[];
    void plain(String value) {
      if (value.isEmpty) return;
      final clean = value
          .replaceAllMapped(RegExp(r'^#{1,5}\s+', multiLine: true), (_) => '')
          .replaceAll(RegExp(r'^\s*\\?[-*] +', multiLine: true), '• ');
      spans.add(TextSpan(text: clean));
    }

    void flush() {
      if (spans.isEmpty) return;
      parts.add(
        Text.rich(
          TextSpan(children: List.of(spans)),
          style: style(15).copyWith(height: 1.7),
        ),
      );
      spans.clear();
    }

    Widget equation(String formula, bool display) {
      final content = formula.trim();
      return tex.Math.tex(
        content,
        mathStyle: display ? tex.MathStyle.display : tex.MathStyle.text,
        textStyle: TextStyle(color: ink, fontSize: display ? 20 : 16),
        onErrorFallback: (_) => Text(content, style: style(15)),
      );
    }

    int start = 0;
    for (final m in _token.allMatches(text)) {
      final display = m[1] != null || m[3] != null;
      final math = m[1] ?? m[2] ?? m[3] ?? m[4];
      final before = text.substring(start, m.start);
      plain(display ? before.trimRight() : before);
      start = m.end;
      if (display) {
        flush();
        if (start < text.length && text[start] == '\n') start++;
        parts.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                primary: false,
                child: equation(math!, true),
              ),
            ),
          ),
        );
      } else if (math != null) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: equation(math, false),
          ),
        );
      } else if (m[5] != null) {
        spans.add(
          TextSpan(
            text: m[5],
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: m[0]!.replaceAll('`', ''),
            style: const TextStyle(fontFamily: 'Consolas'),
          ),
        );
      }
    }
    var tail = text.substring(start);
    if (streaming) {
      tail = tail.replaceFirst(RegExp(r'(\\\[|\\\(|\$\$)[\s\S]*$'), '…');
    }
    plain(tail);
    flush();
    final child = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: parts,
    );
    return selectable ? SelectionArea(child: child) : child;
  }
}
