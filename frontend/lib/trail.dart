part of 'main.dart';

class Landscape extends CustomPainter {
  final int count;
  final int? active;
  final Set<int> done;
  final bool dark;
  const Landscape({
    this.dark = false,
    this.count = 0,
    this.active,
    this.done = const {},
  });
  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height;
    Offset at(double x, double y) => Offset(x * w, y * h);
    final p = Paint();
    void poly(int color, List<double> xy) {
      final path = Path()..moveTo(xy.first * w, xy[1] * h);
      for (int i = 2; i < xy.length; i += 2) {
        path.lineTo(xy[i] * w, xy[i + 1] * h);
      }
      c.drawPath(path..close(), Paint()..color = Color(color));
    }

    c.drawRect(
      Offset.zero & size,
      p
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffc0e6ee), Color(0xfff8f4de), Color(0xff9fcfc2)],
        ).createShader(Offset.zero & size),
    );
    final cover = active == null;
    if (cover) {
      c.save();
      c.translate(0, h * .32);
      c.scale(1, .68);
    }
    final light = at(.81, .2);
    for (int i = 3; i >= 0; i--) {
      c.drawCircle(
        light,
        h * (.06 + i * .018),
        Paint()
          ..color = i == 0 ? const Color(0xffffe0a1) : const Color(0x40fff6d4),
      );
    }
    for (final cloud in [at(.09, .23), at(.91, .33), at(.29, .11)]) {
      for (int i = -2; i <= 2; i++) {
        c.drawOval(
          Rect.fromCenter(
            center: cloud + Offset(i * 22, 0),
            width: 70,
            height: 31 - i.abs() * 9,
          ),
          Paint()..color = const Color(0x94ffffff),
        );
      }
    }
    poly(0xffa1c9c7, [
      0,
      .44,
      .12,
      .29,
      .25,
      .47,
      .5,
      .36,
      .74,
      .54,
      .9,
      .34,
      1,
      .45,
      1,
      1,
      0,
      1,
    ]);
    poly(0xff74aaa9, [
      0,
      .52,
      .23,
      .42,
      .38,
      .64,
      .69,
      .43,
      .79,
      .59,
      1,
      .45,
      1,
      1,
      0,
      1,
    ]);
    poly(0xff397a7d, [
      -.1,
      1,
      .15,
      .68,
      .21,
      .65,
      .33,
      .4,
      .38,
      .38,
      .53,
      .16,
      .68,
      .37,
      .71,
      .48,
      .84,
      .61,
      1,
      .96,
      1,
      1,
    ]);
    poly(0xff68a795, [
      0,
      1,
      .15,
      .68,
      .21,
      .65,
      .33,
      .4,
      .38,
      .38,
      .53,
      .16,
      .5,
      .43,
      .37,
      .65,
      .45,
      .71,
      .26,
      1,
    ]);
    poly(0xff22626b, [
      .53,
      .16,
      .68,
      .37,
      .71,
      .48,
      .84,
      .61,
      1,
      .96,
      .68,
      .79,
      .6,
      .55,
      .56,
      .5,
    ]);
    poly(0xffdeeee4, [
      .33,
      .4,
      .38,
      .38,
      .53,
      .16,
      .68,
      .37,
      .61,
      .34,
      .63,
      .41,
      .56,
      .32,
      .49,
      .4,
      .51,
      .29,
      .43,
      .41,
      .42,
      .36,
    ]);
    poly(0xfff7fcf9, [
      .38,
      .38,
      .53,
      .16,
      .5,
      .31,
      .48,
      .29,
      .43,
      .36,
      .42,
      .33,
    ]);
    poly(0xff367c70, [
      0,
      .71,
      .18,
      .81,
      .44,
      .68,
      .62,
      .82,
      .84,
      .64,
      1,
      .74,
      1,
      1,
      0,
      1,
    ]);
    poly(0xff18585a, [0, .9, .32, .85, .56, .94, .83, .79, 1, .83, 1, 1, 0, 1]);
    final rng = math.Random(8);
    for (int i = 0; i < 100; i++) {
      final x = rng.nextDouble(),
          y = .95 - .23 * (2 * x - 1).abs() + rng.nextDouble() * .24;
      final r = .009 + rng.nextDouble() * .018;
      poly(i % 2 == 0 ? 0xff164e50 : 0xff20665c, [
        x - r,
        y,
        x,
        y - r * 3.7,
        x + r,
        y,
      ]);
    }
    if (cover) c.restore();
    if (dark) {
      c.drawRect(Offset.zero & size, Paint()..color = const Color(0xbb07172e));
      for (int i = 0; i < 68; i++) {
        c.drawCircle(
          at(rng.nextDouble(), rng.nextDouble() * .48),
          rng.nextDouble() * 1.5,
          Paint()..color = const Color(0x9cffffff),
        );
      }
    }
    if (cover) return;
    final pts = routePoints(count).map((v) => at(v.dx, v.dy)).toList();
    for (int i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(
          a.dx + w * .14,
          a.dy - (a.dy - b.dy) * .45,
          b.dx - w * .16,
          b.dy + (a.dy - b.dy) * .45,
          b.dx,
          b.dy,
        );
      c.drawPath(
        path,
        Paint()
          ..color = const Color(0x44092b2e)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8,
      );
      for (final m in path.computeMetrics()) {
        for (double j = 0; j < m.length; j += 12) {
          c.drawPath(
            m.extractPath(j, j + 6),
            Paint()
              ..color = done.contains(i - 1)
                  ? const Color(0xfffdd489)
                  : Colors.white
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 3,
          );
        }
      }
    }
    final peak = pts.last;
    c.drawLine(
      peak,
      peak - const Offset(0, 53),
      Paint()
        ..color = ink
        ..strokeWidth = 2,
    );
    c.drawPath(
      Path()
        ..moveTo(peak.dx, peak.dy - 54)
        ..relativeLineTo(31, 8)
        ..relativeLineTo(-31, 10)
        ..close(),
      Paint()..color = const Color(0xffef7348),
    );
  }

  @override
  bool shouldRepaint(Landscape old) =>
      old.dark != dark ||
      old.count != count ||
      old.active != active ||
      old.done != done;
}

List<Offset> routePoints(int count) => [
  for (int i = 0; i < count; i++)
    Offset(
      i == count - 1 ? 0.53 : .5 + .24 * math.sin(i * 2 - 1),
      count == 1 ? 0.24 : .87 - .71 * i / (count - 1),
    ),
];

class Trail extends StatefulWidget {
  final Workspace w;
  final Library lib;
  final ProviderConfig config;
  final ValueChanged<int> go;
  const Trail(this.w, this.lib, this.config, this.go, {super.key});
  @override
  State<Trail> createState() => _TrailState();
}

class _TrailState extends State<Trail> {
  Workspace get w => widget.w;
  Library get lib => widget.lib;
  String error = '';
  CourseSearch? search;
  HttpClient? http;
  @override
  void dispose() {
    search?.close();
    http?.close(force: true);
    super.dispose();
  }

  void stopPlanning() {
    final client = http;
    if (client == null) return;
    setState(() {
      http = null;
      error = '已停止规划，原路径保持不变。';
    });
    w.progress(client);
    search?.close();
    search = null;
    client.close(force: true);
  }

  Future<void> buildPath() async {
    final id = lib.focus!;
    var book = w.plan?['book'] as String? ?? '';
    var schedule = w.plan?['schedule'] as String? ?? '';
    var aim = w.plan?['goal'] as String? ?? '';
    String pasted = '';
    XFile? file;
    bool keepExcerpt = false;
    bool full = w.plan?['full'] ?? true;
    var online = w.webSearch;
    final topic = lib.topic;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) => AlertDialog(
          title: Text('规划 · $topic'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  sub('以下均可选填。留空时，导师会参考当前节点和年级。'),
                  const SizedBox(height: 16),
                  TextFormField(
                    initialValue: aim,
                    decoration: const InputDecoration(
                      labelText: '学习目的',
                      hintText: '期末复习、入门或完成项目',
                    ),
                    onChanged: (v) => aim = v,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: book,
                    decoration: const InputDecoration(labelText: '教材、作者与版本'),
                    onChanged: (v) => change(() => book = v.trim()),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    decoration: const InputDecoration(
                      labelText: '粘贴教材目录或带标题的原文（选填）',
                    ),
                    minLines: 2,
                    maxLines: 5,
                    maxLength: 40000,
                    onChanged: (v) => pasted = v.trim(),
                  ),
                  if (catalogRecord(book) != null &&
                      pasted.isEmpty &&
                      file == null)
                    sub('可用备用资料 · 李艳华、王新顺《大学物理教程（下册）》第 2 版章目，无正文。需要其他版次请填写版本。'),
                  Wrap(
                    children: [
                      TextButton.icon(
                        icon: const Icon(Icons.attach_file),
                        label: Text(file?.name ?? '选择 PDF / TXT / MD 教材'),
                        onPressed: () async {
                          final f = await openFile(
                            acceptedTypeGroups: [
                              const XTypeGroup(
                                label: '教材',
                                extensions: ['pdf', 'txt', 'md'],
                              ),
                            ],
                          );
                          if (ctx.mounted && f != null) change(() => file = f);
                        },
                      ),
                      if (file != null)
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => change(() => file = null),
                        ),
                    ],
                  ),
                  sub('优先使用粘贴内容，其次使用文件。生成时目录和节选会发送到你配置的模型，文件不发给搜索服务。扫描版请粘贴目录。'),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('本机保存按章节选，供出题使用'),
                    subtitle: sub('每章最多 900 字。出题时会将该章节选发给当前模型。'),
                    value: keepExcerpt,
                    onChanged: (v) => change(() => keepExcerpt = v!),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('覆盖所提供目录中的全部章节'),
                    subtitle: sub('取消可按目标选章或使用不连续的节选'),
                    value: full,
                    onChanged: (v) => change(() => full = v!),
                  ),
                  TextFormField(
                    initialValue: schedule,
                    decoration: const InputDecoration(labelText: '已有基础和可用时间'),
                    onChanged: (v) => schedule = v,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('联网找大纲和学习资料'),
                    subtitle: sub(
                      w.webSearch ? 'Exa 只接收节点名、教材和检索词。' : '在设置的工具页开启网页搜索后可用。',
                    ),
                    value: online,
                    onChanged: w.webSearch
                        ? (v) => change(() => online = v)
                        : null,
                  ),
                  sub(
                    '模型会使用当前节点的笔记摘录、近期问答与练习。${w.plan == null ? "" : "原路径和进度将归档，可随时恢复。"}',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('生成路径'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted || id != w.node) return;
    final goal = aim;
    final tracker = w;
    String searchStatus = '';
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    setState(() {
      http = client;
      error = '';
    });
    try {
      tracker.progress(client, '正在整理个人学习记录…');
      final material = {
        ...contextFor(w, lib, id),
        '学习目标': goal,
        '教材': book,
        '基础和时间': schedule,
      };
      final sources = <Data>[];
      final local = file;
      if (pasted.isNotEmpty || local != null) {
        tracker.progress(client, '正在本地提取教材文字…');
        String excerpt = pasted;
        if (excerpt.isEmpty && local != null) {
          if (local.name.toLowerCase().endsWith('.pdf')) {
            final result = await bridge({'op': 'textbook', 'path': local.path});
            if (result['error'] != null) throw FormatException(result['error']);
            excerpt = result['text'];
          } else {
            excerpt = utf8.decode(
              await local
                  .openRead(0, math.min(await local.length(), 160000))
                  .expand((e) => e)
                  .toList(),
              allowMalformed: true,
            );
          }
        }
        if (excerpt.trim().isEmpty) throw const FormatException('教材为空，请粘贴目录。');
        sources.add({
          'title': pasted.isNotEmpty ? '手动提供的教材目录或节选' : '本地节选 · ${local!.name}',
          'excerpt': clipText(excerpt, 40000),
        });
      } else {
        final cached = catalogRecord(book);
        if (online) {
          try {
            sources.addAll(
              await (search = CourseSearch()).collect(topic, book, (label) {
                if (mounted && http == client) tracker.progress(client, label);
              }),
            );
          } catch (e) {
            if (book.isEmpty) rethrow;
            searchStatus = e is FormatException ? e.message : '未能连接教材检索服务';
            if (cached == null) {
              throw FormatException('$searchStatus。请稍后重试，或粘贴目录、选择本地教材。');
            }
          }
        }
        if (cached != null &&
            (sources.isEmpty ||
                !(cached['excerpt'] as String)
                    .split('\n')
                    .skip(1)
                    .every(
                      (h) =>
                          compactBook(sources.first['excerpt'])
                              .contains(compactBook(h)),
                    ))) {
          if (searchStatus.isEmpty) {
            searchStatus = online ? '网页目录不完整或无匹配' : '联网检索已关闭';
          }
          searchStatus += '。本次使用第 2 版章目缓存，无教材正文。';
          sources
            ..clear()
            ..add(cached);
        }
        if (book.isNotEmpty && sources.isEmpty) {
          throw const FormatException('未查到能核对书名与章节的教材。请补充作者版本、粘贴目录或选择教材文件。');
        }
      }
      if (!mounted || http != client || id != tracker.node) return;
      if (book.isNotEmpty || pasted.isNotEmpty || local != null) {
        tracker.progress(client, '导师正在阅读教材并核对章节…');
        final chapters = await readIndex(
          widget.config,
          client,
          sources.first,
          book,
          full: full,
        );
        material['章节表'] = <String, String>{
          for (final (i, h) in chapters.indexed) '${i + 1}': h,
        };
        material['覆盖全部'] = full;
      }
      if (!mounted || http != client || id != tracker.node) return;
      material['检索来源'] = [
        for (final (i, s) in sources.indexed) {'编号': i + 1, ...s},
      ];
      tracker.progress(client, '正在编排学习阶段、阅读材料和练习…');
      final steps = await generate(widget.config, client, planning, material);
      if (!mounted || http != client || id != w.node) return;
      w.replacePlan(id, {
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        'goal': goal,
        'book': book,
        'schedule': schedule,
        'full': full,
        'searchStatus': searchStatus,
        'basis': material['章节表'] == null
            ? '模型自主分组'
            : full
            ? '按教材完整覆盖'
            : '模型按目标选章',
        'chapterCount': (material['章节表'] as Map?)?.length,
        if (keepExcerpt && material['章节表'] != null)
          'excerpts': sectionEvidence(
            sources.first['excerpt'],
            (material['章节表'] as Map<String, String>).values,
          ),
        'sources': [
          for (final s in sources) {...s}..remove('excerpt'),
        ],
        'index': 0,
        'steps': [
          for (final s in steps)
            {
              for (final field in [
                'phase',
                'title',
                'goal',
                'reading',
                'task',
                'check',
                'minutes',
                'source',
              ])
                field: s[field],
            },
        ],
      });
      w.save();
    } catch (e) {
      if (!mounted || http != client || id != w.node) return;
      error = e is FormatException ? e.message : '生成失败，请检查模型服务。';
    } finally {
      client.close(force: true);
      if (mounted && http == client) {
        tracker.progress(client);
        search = null;
        setState(() => http = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = w.plan;
    final sources = List<Data>.from(plan?['sources'] ?? []);
    final steps = List<Data>.from(plan?['steps'] ?? []);
    final phases = steps.map((e) => e['phase'] as String).toSet().toList();
    final done = <int>{
      for (final (i, p) in phases.indexed)
        if (steps.where((s) => s['phase'] == p).every((s) => s['done'] == true))
          i,
    };
    final step = w.step;
    String phaseName(int i) {
      final name = shortHeading(phases[i]);
      return name.isEmpty
          ? steps.firstWhere((s) => s['phase'] == phases[i])['title']
          : name;
    }

    final active = step == null ? 0 : phases.indexOf(step['phase']);
    final count = steps.where((e) => e['done'] == true).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: math.max(360.0, phases.length * 86.0),
            child: LayoutBuilder(
              builder: (_, c) => Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: Landscape(
                      dark: night,
                      count: phases.length,
                      active: step == null ? null : active,
                      done: done,
                    ),
                  ),
                  if (step == null)
                    Positioned(
                      left: 22,
                      top: 20,
                      right: 18,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lib.topic,
                            style: style(24, ink, bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          sub('从学习目标出发，规划你的登山路线'),
                        ],
                      ),
                    ),
                  if (step != null)
                    for (final (i, v) in routePoints(phases.length).indexed)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: v.dy * c.maxHeight - 18,
                        child: Align(
                          alignment: Alignment(v.dx * 2 - 1, 0),
                          child: Tooltip(
                            message: phases[i],
                            child: ActionChip(
                              backgroundColor: i == active
                                  ? night
                                        ? mint
                                        : const Color(0xffffdfa5)
                                  : surface,
                              label: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: c.maxWidth * .65,
                                ),
                                child: Text(
                                  '${done.contains(i) ? "✓ " : ""}${phaseName(i)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              onPressed: () {
                                plan!['index'] = steps.indexWhere(
                                  (e) => e['phase'] == phases[i],
                                );
                                w.save();
                              },
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (step != null) ...[
          panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: title(phaseName(active))),
                    sub('$count / ${steps.length} 节'),
                  ],
                ),
                const SizedBox(height: 10),
                sub(
                  '${plan?["basis"] ?? "历史路径"} · ${phases.length} 个阶段 · ${steps.length} 小节${plan?["chapterCount"] == null ? "" : " · 教材目录共 ${plan!["chapterCount"]} 章"}',
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: count / steps.length,
                  color: accent,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (i, s) in steps.indexed)
                      if (s['phase'] == step['phase'])
                        ChoiceChip(
                          label: Text(
                            '${s["done"] == true ? "✓ " : ""}${s["title"]}',
                          ),
                          selected: s == step,
                          onSelected: (_) {
                            plan!['index'] = i;
                            w.save();
                          },
                        ),
                  ],
                ),
                const Divider(height: 30),
                title(step['title']),
                sub('预计 ${step["minutes"]} 分钟 · ${step["goal"]}'),
                for (final t in [
                  ('阅读', 'reading'),
                  ('动手', 'task'),
                  ('验收', 'check'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        tag(t.$1),
                        const SizedBox(width: 12),
                        Expanded(child: SelectableText(step[t.$2])),
                      ],
                    ),
                  ),
                if ((step['source'] ?? 0) > 0 &&
                    step['source'] <= sources.length)
                  sourceLink(context, sources[step['source'] - 1]),
                if (plan?['excerpts']?[step['reading']] != null)
                  ExpansionTile(
                    title: const Text('查看本章资料节选'),
                    children: [
                      SelectableText(plan!['excerpts'][step['reading']]),
                    ],
                  ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    FilledButton(
                      onPressed: () => widget.go(4),
                      child: const Text('本节练习 · 10 题'),
                    ),
                    OutlinedButton(
                      onPressed: () => widget.go(1),
                      child: const Text('向导师提问'),
                    ),
                    TextButton(
                      onPressed: () {
                        step['done'] = step['done'] != true;
                        if (step['done'] == true &&
                            plan!['index'] < steps.length - 1) {
                          plan['index']++;
                        }
                        w.save();
                      },
                      child: Text(step['done'] == true ? '撤销完成' : '学完本节'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(plan == null ? '制定学习路径' : '调整目标'),
              if (plan != null)
                sub(
                  '${phases.length} 个阶段 · ${steps.length} 节 · 共 ${steps.fold<int>(0, (n, s) => n + (s["minutes"] as int))} 分钟',
                ),
              if (plan != null && (plan['searchStatus'] ?? '') != '')
                sub(plan['searchStatus']),
              if (plan != null && w.archived(w.node!).isNotEmpty)
                ExpansionTile(
                  title: const Text('历史路径 · 可恢复进度'),
                  children: [
                    for (final old in w.archived(w.node!))
                      ListTile(
                        title: Text(
                          (old['book'] ?? '') == '' ? old['goal'] : old['book'],
                        ),
                        subtitle: Text(
                          '已完成 ${(old["steps"] as List).where((s) => s["done"] == true).length} / ${old["steps"].length} 节',
                        ),
                        trailing: TextButton(
                          onPressed: http != null
                              ? null
                              : () {
                                  w.replacePlan(w.node!, old);
                                  w.save();
                                },
                          child: const Text('切换到此版'),
                        ),
                      ),
                  ],
                ),
              if (plan != null && sources.isEmpty) sub('本次规划仅使用本地学习背景与模型知识'),
              if (sources.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text('检索资料 · ${sources.length} 条'),
                  children: [
                    for (final s in sources)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: sourceLink(context, s),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: http == null && lib.focus != null ? buildPath : null,
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: Text(
                  http != null
                      ? '正在规划…'
                      : plan == null
                      ? '生成学习路径'
                      : '重新规划',
                ),
              ),
              if (http != null)
                TextButton.icon(
                  onPressed: stopPlanning,
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('停止规划'),
                ),
              if (error != '') Text(error),
              sub('可以指定教材、学习目的和时间。请以教材实际目录为准。'),
            ],
          ),
        ),
      ],
    );
  }
}
