part of 'main.dart';

class Exam extends StatefulWidget {
  final Workspace w;
  final Library lib;
  final ProviderConfig config;
  final ValueChanged<int> go;
  const Exam(this.w, this.lib, this.config, this.go, {super.key});
  @override
  State<Exam> createState() => _ExamState();
}

class _ExamState extends State<Exam> {
  Workspace get w => widget.w;
  HttpClient? http;
  String error = '';
  @override
  void dispose() {
    http?.close(force: true);
    super.dispose();
  }

  Future<void> start() async {
    final id = w.node!, plan = w.plan!, index = plan['index'];
    final previous = attempts.firstOrNull;
    final material = {
      ...contextFor(w, widget.lib, id),
      '目标': plan['goal'],
      '本节': w.step,
      if (previous != null)
        '上一份题目与作答结果，避免重复': [
          for (final (i, q) in (previous['items'] as List).indexed)
            [q['question'], q['answer'] == previous['picks'][i]],
        ],
    };
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    setState(() {
      http = client;
      error = '';
    });
    final tracker = w;
    tracker.progress(client, '正在生成十道单选题并核对选项…');
    try {
      final items = await generate(
        widget.config,
        client,
        examination,
        material,
      );
      if (!mounted || w.node != id || w.plan != plan) return;
      w.quizzes.insert(0, {
        'node': id,
        'plan': plan['id'],
        'index': index,
        'title': plan['steps'][index]['title'],
        'items': items,
        'picks': List<int>.filled(10, -1),
      });
      w.save();
    } catch (e) {
      error = e is FormatException ? e.message : '出题失败，请检查模型服务。';
    } finally {
      tracker.progress(client);
      client.close(force: true);
      if (mounted) setState(() => http = null);
    }
  }

  Iterable<Data> get attempts => w.quizzes.where(
    (r) =>
        r['node'] == w.node &&
        r['plan'] == w.plan?['id'] &&
        r['index'] == w.plan?['index'],
  );
  Widget question(Data paper, int i) {
    final q = paper['items'][i],
        picked = paper['picks'][i],
        submitted = paper.containsKey('score');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TeachingText('${i + 1}. ${q["question"]}'),
            const SizedBox(height: 8),
            for (int j = 0; j < 4; j++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Material(
                  color: submitted && q['answer'] == j
                      ? mint
                      : submitted && picked == j
                      ? const Color(0xffffe9db)
                      : picked == j
                      ? const Color(0xffdceafa)
                      : paperColor,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: submitted
                        ? null
                        : () {
                            paper['picks'][i] = j;
                            w.save();
                          },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            picked == j
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            size: 18,
                            color: accent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TeachingText(
                              '${"ABCD"[j]}    ${q["options"][j]}',
                              selectable: false,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (submitted) ...[
              const Divider(),
              tag('正确答案 ${"ABCD"[q["answer"]]}'),
              const SizedBox(height: 6),
              TeachingText(q['explanation']),
            ],
          ],
        ),
      ),
    );
  }

  static const paperColor = Color(0xfff5f8f9);
  @override
  Widget build(BuildContext context) {
    final step = w.step;
    final sheet = attempts.firstOrNull;
    final picked = sheet == null ? <int>[] : List<int>.from(sheet['picks']);
    final count = picked.where((v) => v >= 0).length;
    final submitted = sheet?['score'] != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(
                step == null
                    ? '还没有学习阶段'
                    : '${step["phase"]} · ${step["title"]}',
              ),
              sub(step?['goal'] ?? '先为这个节点规划路径，选择一个小节再来练习。'),
              TextButton(
                onPressed: () => widget.go(3),
                child: Text(step == null ? '前往学习路径' : '切换小节'),
              ),
              if (sheet != null) ...[
                tag(
                  submitted
                      ? '已交卷 · ${sheet["score"]} / 100'
                      : '已作答 $count / 10 · 交卷后查看解析',
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(value: count / 10),
                const SizedBox(height: 12),
              ],
              if (step != null && (sheet == null || submitted))
                FilledButton(
                  onPressed: http == null ? start : null,
                  child: Text(
                    http != null
                        ? '正在命题…'
                        : submitted
                        ? '再练十题'
                        : '生成本节十道单选题',
                  ),
                ),
              if (sheet == null) sub('生成时将向当前模型发送本节目标、笔记摘录和近期问答。'),
              if (error != '') Text(error, style: style(14, Colors.deepOrange)),
              if (step != null) sub('题目和解析由模型生成，每题 10 分。成绩用于自查。'),
            ],
          ),
        ),
        if (sheet != null) ...[
          for (int i = 0; i < 10; i++) question(sheet, i),
          if (!submitted)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: FilledButton(
                onPressed: count != 10
                    ? null
                    : () async {
                        if (await confirmText(
                          context,
                          '确认交卷？',
                          '交卷后不可修改，可查看全部答案和解析。',
                          '交卷',
                        )) {
                          sheet['score'] =
                              [
                                for (int i = 0; i < 10; i++)
                                  if (picked[i] == sheet['items'][i]['answer'])
                                    i,
                              ].length *
                              10;
                          w.save();
                        }
                      },
                child: Text('统一交卷 · $count / 10'),
              ),
            ),
          if (submitted) Center(child: title('本次得分 ${sheet["score"]} / 100')),
        ],
        for (final old in w.quizzes.where(
          (r) => r['node'] == w.node && r != sheet && r['score'] != null,
        ))
          ExpansionTile(
            title: Text('${old["title"]} · ${old["score"]} 分'),
            children: [for (int i = 0; i < 10; i++) question(old, i)],
          ),
      ],
    );
  }
}
