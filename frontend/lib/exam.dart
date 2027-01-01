part of 'main.dart';

Future<bool> saveGrade(Workspace workspace, Library library, Data paper) async {
  if (paper['inFlight'] == true || library.busy || workspace.error.isNotEmpty) {
    return false;
  }
  paper['inFlight'] = true;
  try {
    final ok = await library.send(
      paper['withdrawn'] == true ? 'withdrawGrade' : 'grade',
      {
        'id': paper['node'],
        'attempt': paper['attempt'],
        'score': paper['score'],
      },
    );
    if (ok) paper['synced'] = true;
    return ok;
  } finally {
    paper.remove('inFlight');
    workspace.save();
  }
}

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

  void stopExam() {
    final client = http;
    if (client == null) return;
    setState(() {
      http = null;
      error = '已停止命题，原试卷保持不变。';
    });
    w.progress(client);
    client.close(force: true);
  }

  Future<void> start() async {
    final id = w.node!, plan = w.plan!, index = plan['index'];
    final previous = attempts.where((p) => p['withdrawn'] != true).firstOrNull;
    final material = {
      ...contextFor(w, widget.lib, id),
      '目标': plan['goal'],
      '本节': w.step,
      if (plan['excerpts']?[w.step!['reading']] != null)
        '本章原文节选': plan['excerpts'][w.step!['reading']],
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
    bool current() =>
        mounted &&
        http == client &&
        w.node == id &&
        w.plan == plan &&
        plan['index'] == index;
    tracker.progress(client, '正在生成十道单选题并核对选项…');
    try {
      final items = await generate(
        widget.config,
        client,
        examination,
        material,
      );
      if (!current()) return;
      w.quizzes.insert(0, {
        'attempt': DateTime.now().microsecondsSinceEpoch.toString(),
        'node': id,
        'plan': plan['id'],
        'index': index,
        'title': plan['steps'][index]['title'],
        'items': items,
        'picks': List<int>.filled(10, -1),
      });
      w.save();
    } catch (e) {
      if (!current()) return;
      error = e is FormatException ? e.message : '出题失败，请检查模型服务。';
    } finally {
      client.close(force: true);
      if (mounted && http == client) {
        tracker.progress(client);
        setState(() => http = null);
      }
    }
  }

  Iterable<Data> get attempts => w.quizzes.where(
    (r) =>
        r['node'] == w.node &&
        r['plan'] == w.plan?['id'] &&
        r['index'] == w.plan?['index'],
  );
  bool syncing = false;
  Future<void> syncPaper(Data paper, {bool withdraw = false}) async {
    if (syncing) return;
    final workspace = w;
    final library = widget.lib;
    setState(() => syncing = true);
    if (withdraw) {
      paper['withdrawn'] = true;
      paper['synced'] = false;
      workspace.save();
    }
    final ok = await saveGrade(workspace, library, paper);
    if (mounted) {
      setState(() {
        syncing = false;
        if (ok) error = '';
      });
    }
  }

  Widget syncStatus(Data paper) {
    if (paper['attempt'] == null) return sub('历史试卷 · 未写入掌握记录');
    if (paper['withdrawn'] == true && paper['synced'] == true) {
      return sub('已撤销，保留原卷供查阅');
    }
    final saved = paper['synced'] == true;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        sub(
          saved
              ? '已写入节点学习记录'
              : paper['withdrawn'] == true
              ? '撤销待同步'
              : '成绩已保存在本机，等待同步到记忆库',
        ),
        TextButton(
          onPressed: syncing || widget.lib.busy
              ? null
              : () async {
                  if (saved &&
                      !await confirmText(
                        context,
                        '撤销本卷的学习记录？',
                        '保留原卷和分数，后续答疑和训练将不再引用本卷。',
                        '撤销',
                      )) {
                    return;
                  }
                  if (mounted) await syncPaper(paper, withdraw: saved);
                },
          child: Text(saved ? '撤销记录' : '重试同步'),
        ),
      ],
    );
  }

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
                      ? night
                            ? const Color(0xff583424)
                            : const Color(0xffffe9db)
                      : picked == j
                      ? night
                            ? const Color(0xff233e60)
                            : const Color(0xffdceafa)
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
              sub(switch (q['verification']) {
                'local' => '数值已由程序验算',
                'review' => '模型独立复答一致，仍可能有误',
                _ => '历史题目 · 未复核',
              }),
            ],
          ],
        ),
      ),
    );
  }

  static Color get paperColor =>
      night ? const Color(0xff111e29) : const Color(0xfff5f8f9);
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
              if (http != null)
                TextButton.icon(
                  onPressed: stopExam,
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('停止命题'),
                ),
              if (sheet == null) sub('生成时发送本节目标、已保存的章节节选、笔记摘录、近期练习与问答。'),
              if (sheet != null && submitted) syncStatus(sheet),
              if (error != '') Text(error, style: style(14, Colors.deepOrange)),
              if (step != null) sub('每题 10 分。模型复答仍可能出错，争议试卷可撤销。'),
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
                          '交卷后保存本卷，错题将供后续答疑和复习使用。可撤销学习记录。',
                          '交卷',
                        )) {
                          sheet['score'] =
                              [
                                for (int i = 0; i < 10; i++)
                                  if (picked[i] == sheet['items'][i]['answer'])
                                    i,
                              ].length *
                              10;
                          sheet['submittedAt'] = DateTime.now()
                              .toIso8601String();
                          w.save();
                          if (mounted && sheet['attempt'] != null) {
                            await syncPaper(sheet);
                          }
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
            children: [
              syncStatus(old),
              for (int i = 0; i < 10; i++) question(old, i),
            ],
          ),
      ],
    );
  }
}
