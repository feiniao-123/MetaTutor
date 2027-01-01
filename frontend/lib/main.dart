import 'package:file_selector/file_selector.dart'
    show openFile, XFile, XTypeGroup;

import 'dart:io';

import 'package:flutter/gestures.dart' show PointerScrollEvent;

import 'provider.dart';

import 'package:url_launcher/url_launcher.dart' show launchUrl, LaunchMode;
import 'package:flutter_math_fork/flutter_math.dart' as tex;

import 'package:flutter/services.dart';

import 'dart:math' as math;

import 'library.dart';

import 'package:material_ui/material_ui.dart';

import 'dart:convert';

import 'tools.dart';
import 'remote.dart';
import 'workspace.dart';

part 'graph_page.dart';
part 'chat.dart';
part 'curriculum.dart';
part 'desk.dart';
part 'mentor.dart';
part 'teaching_text.dart';
part 'research.dart';
part 'exam.dart';
part 'review.dart';
part 'integrations.dart';
part 'setup.dart';
part 'preferences.dart';
part 'trail.dart';
part 'textbooks.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
  final f = File('$dir/MetaTutor/provider.dat');
  ProviderConfig? config;
  bool failed = false;
  try {
    config = await ProviderConfig.load(f);
  } catch (_) {
    failed = true;
  }
  runApp(
    MainApp(
      Workspace(File('$dir/MetaTutor/shell-v1.json'))..load(),
      config: config,
      failed: failed,
    ),
  );
}

const palettes = [
  ('松绿', Color(0xff087d71), Color(0xff70deca)),
  ('湖蓝', Color(0xff2262aa), Color(0xff94caff)),
  ('鸢紫', Color(0xff7550b3), Color(0xffcbb2ff)),
  ('琥珀', Color(0xff965710), Color(0xffffbe74)),
  ('玫瑰', Color(0xffad395f), Color(0xffffabc5)),
];
// The desktop shell and its overlay routes share a single active palette.
bool night = false;
int activePalette = 0;
Color get ink => night ? const Color(0xffe2ecf3) : const Color(0xff192e38);
Color get muted => night ? const Color(0xffa7bac7) : const Color(0xff647784);
Color get accent =>
    night ? palettes[activePalette].$3 : palettes[activePalette].$2;
Color get surface => night ? const Color(0xff1c2833) : Colors.white;
Color get mint =>
    Color.alphaBlend(accent.withValues(alpha: night ? .17 : .11), surface);
Color get edge => night ? const Color(0xff344653) : const Color(0xffe1e8e8);
Color get paper => night ? const Color(0xff101922) : const Color(0xfff6f8f9);
const labels = ['学习工作台', '导师答疑', '知识图谱', '学习路径', '专项练习', '设置'];
const icons = [
  Icons.grid_view_rounded,
  Icons.forum_outlined,
  Icons.hub_outlined,
  Icons.route_outlined,
  Icons.edit_note_rounded,
  Icons.settings_outlined,
];
TextStyle style(
  double size, [
  Color? color,
  FontWeight weight = FontWeight.w500,
]) => TextStyle(
  fontSize: size,
  color: color ?? ink,
  fontWeight: weight,
  height: 1.45,
);
const bold = FontWeight.w700;
Widget title(String t) => Text(t, style: style(18, ink, bold));
Widget sub(String t) => Text(t, style: style(13, muted));
Widget panel(Widget child, {double pad = 22}) => Container(
  width: double.infinity,
  padding: EdgeInsets.all(pad),
  decoration: BoxDecoration(
    color: surface,
    border: Border.all(color: edge),
    borderRadius: BorderRadius.circular(18),
  ),
  child: Material(type: MaterialType.transparency, child: child),
);
Widget tag(String s) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
  decoration: BoxDecoration(
    color: mint,
    borderRadius: BorderRadius.circular(8),
  ),
  child: Text(s, style: style(12, accent, bold)),
);

class MainApp extends StatelessWidget {
  final Workspace w;
  final Library? library;
  final ProviderConfig? config;
  final bool failed;
  const MainApp(
    this.w, {
    super.key,
    this.library,
    this.config,
    this.failed = false,
  });
  @override
  Widget build(BuildContext context) => MediaQuery.fromView(
    view: View.of(context),
    child: ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        night =
            w.appearance == 'night' ||
            (w.appearance == 'system' &&
                MediaQuery.platformBrightnessOf(context) == Brightness.dark);
        activePalette = w.palette.clamp(0, palettes.length - 1);
        return MaterialApp(
          title: 'MetaTutor',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'Microsoft YaHei UI',
            scaffoldBackgroundColor: paper,
            colorScheme:
                ColorScheme.fromSeed(
                  seedColor: accent,
                  brightness: night ? Brightness.dark : Brightness.light,
                ).copyWith(
                  primary: accent,
                  surface: surface,
                  onPrimary: night ? paper : Colors.white,
                ),
            dividerColor: edge,
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: paper,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          builder: (ctx, child) => ListenableBuilder(
            listenable: w,
            builder: (_, _) => MediaQuery(
              data: MediaQuery.of(ctx)
                  .copyWith(textScaler: TextScaler.linear(w.fontScale)),
              child: child!,
            ),
          ),
          home: Gate(w, library, config, failed),
        );
      },
    ),
  );
}

class Gate extends StatefulWidget {
  final Workspace w;
  final Library? lib;
  final ProviderConfig? config;
  final bool failed;
  const Gate(this.w, this.lib, this.config, this.failed, {super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  late ProviderConfig? config = widget.config;
  Future<void> commit(ProviderConfig value) async {
    final file = widget.w.file;
    if (file != null) {
      await value.save(File('${file.parent.path}/provider.dat'));
    }
    if (mounted) setState(() => config = value);
  }

  @override
  Widget build(BuildContext context) => widget.w.blocked
      ? Scaffold(
          body: Center(
            child: ListenableBuilder(
              listenable: widget.w,
              builder: (_, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  title('学习记录读取失败，保存已暂停'),
                  SelectableText(widget.w.error),
                  for (final backup in [false, true])
                    TextButton(
                      onPressed: () {
                        final recovered = widget.w.recover(backup: backup);
                        if (recovered != null) {
                          runApp(
                            KeyedSubtree(
                              key: UniqueKey(),
                              child: MainApp(
                                recovered,
                                config: config,
                                failed: widget.failed,
                              ),
                            ),
                          );
                        }
                      },
                      child: Text(backup ? '从上次备份恢复并留存损坏文件' : '重新读取'),
                    ),
                ],
              ),
            ),
          ),
        )
      : config == null
      ? AccessPage(commit, failed: widget.failed)
      : !years.containsKey(widget.w.grade)
      ? GradePage((y) {
          widget.w.grade = y;
          widget.w.save();
          setState(() {});
        })
      : Shell(widget.w, widget.lib, config!, commit);
}

class Shell extends StatefulWidget {
  final ProviderConfig config;
  final Future<void> Function(ProviderConfig) commit;
  final Library? library;
  const Shell(this.w, this.library, this.config, this.commit, {super.key});
  final Workspace w;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  Workspace get w => widget.w;
  int page = 0;
  final graph = GlobalKey<_GraphPageState>();
  final chat = GlobalKey<ChatState>();
  late final Library lib;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    lib = widget.library ?? Library(bridge);
    lib.showBasics = w.showBasics;
    lib.focus = w.node;
    lib.addListener(changed);
    if (w.error.isEmpty) {
      lib.initialize({
        'grade': w.grade,
        'seeds': seeds(w.grade!),
        'chats': w.chats,
        'legacy': [for (int i = 0; i < stages.length; i++) w.notes[i] ?? ''],
      });
    }
  }

  bool syncingPapers = false;
  Future<void> flushGrades() async {
    if (syncingPapers || lib.busy || lib.error.isNotEmpty || !mounted) return;
    syncingPapers = true;
    try {
      for (final paper in w.quizzes.reversed.toList()) {
        if (!mounted || lib.busy || w.error.isNotEmpty) break;
        if (paper['score'] == null ||
            paper['attempt'] == null ||
            paper['synced'] == true ||
            !lib.nodes.containsKey(paper['node'])) {
          continue;
        }
        if (!await saveGrade(w, lib, paper)) break;
      }
    } finally {
      syncingPapers = false;
    }
  }

  void changed() {
    if (!lib.nodes.containsKey(lib.focus)) return;
    final id = lib.focus!;
    bool dirty = w.reconcile(lib.nodes);
    for (final c in w.chats) {
      if (!lib.nodes.containsKey(c['node'])) {
        c['node'] =
            (lib.data['dialogs']?[c['id']] as List?)
                ?.where(lib.nodes.containsKey)
                .firstOrNull ??
            lib.task(c['stage']) ??
            id;
        dirty = true;
      }
    }
    if (w.node != id || dirty) {
      w.node = id;
      w.save();
    }
    if (!lib.busy &&
        !syncingPapers &&
        lib.error.isEmpty &&
        w.quizzes.any(
          (q) =>
              q['score'] != null &&
              q['attempt'] != null &&
              q['synced'] != true &&
              q['inFlight'] != true,
        )) {
      Future.microtask(flushGrades);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    lib.removeListener(changed);
    super.dispose();
  }

  void go(int p, [int? ignored]) {
    if (p == 2) graph.currentState?.view(ignored == 1);
    setState(() => page = p);
  }

  void open(Data row) {
    lib.choose(row['node']);
    chat.currentState?.select(row);
    go(1);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([w, lib]),
    builder: (context, _) => LayoutBuilder(
      builder: (context, c) {
        lib.pinned = {
          ...w.plans.keys,
          for (final r in [...w.chats, ...w.quizzes])
            if (r['node'] is String &&
                (r['items'] != null ||
                    r['draft'] != '' ||
                    (r['messages'] as List).isNotEmpty))
              r['node'],
        };
        final compact = c.maxWidth < 900;
        final narrow = c.maxWidth < 650;
        return Scaffold(
          drawer: narrow
              ? Drawer(width: 230, child: sidebar(false, true))
              : null,
          body: Row(
            children: [
              if (!narrow) sidebar(compact, false),
              Expanded(
                child: Column(
                  children: [
                    Container(
                      height: 68,
                      color: surface,
                      padding: EdgeInsets.symmetric(
                        horizontal: narrow ? 8 : 28,
                      ),
                      child: Row(
                        children: [
                          if (narrow)
                            Builder(
                              builder: (ctx) => IconButton(
                                onPressed: () => Scaffold.of(ctx).openDrawer(),
                                icon: const Icon(Icons.menu),
                              ),
                            ),
                          Expanded(
                            child: Text(
                              [3, 4].contains(page)
                                  ? '${labels[page]}   /   ${lib.topic}'
                                  : labels[page],
                              style: style(19, ink, bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (c.maxWidth > 500) ...[
                            sub(
                              lib.error.isNotEmpty
                                  ? '记忆库需检查'
                                  : lib.data.isEmpty
                                  ? '正在连接'
                                  : '本地记忆库',
                            ),
                            const SizedBox(width: 18),
                          ],
                          if (!narrow) ...[
                            const SizedBox(width: 16),
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: mint,
                              child: Icon(
                                Icons.person_outline_rounded,
                                color: accent,
                                size: 21,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    ValueListenableBuilder<Map<Object, String>>(
                      valueListenable: w.jobs,
                      builder: (_, jobs, child) => jobs.isEmpty
                          ? const SizedBox.shrink()
                          : ColoredBox(
                              color: mint,
                              child: Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.auto_awesome,
                                          size: 15,
                                          color: accent,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            jobs.values.join('   ·   '),
                                            style: style(12, accent, bold),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  LinearProgressIndicator(
                                    semanticsLabel: jobs.values.join('，'),
                                    color: accent,
                                    minHeight: 3,
                                  ),
                                ],
                              ),
                            ),
                    ),
                    if (w.error.isNotEmpty)
                      MaterialBanner(
                        content: Text(w.error),
                        actions: [
                          TextButton(
                            onPressed: w.save,
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1260),
                          child: IndexedStack(
                            index: page,
                            children: [
                              for (final (i, view) in [
                                NodeLayout(
                                  lib,
                                  Desk(
                                    w,
                                    lib,
                                    go,
                                    open,
                                    (r) => chat.currentState?.remove(r),
                                  ),
                                ),
                                NodeLayout(
                                  lib,
                                  ChatPage(
                                    w,
                                    lib,
                                    widget.config,
                                    (p, i) => go(p),
                                    node: w.node,
                                    key: chat,
                                  ),
                                ),
                                GraphPage(
                                  lib,
                                  (i) => go(1),
                                  key: graph,
                                  chats: w.chats,
                                  open: open,
                                ),
                                Trail(
                                  w,
                                  lib,
                                  widget.config,
                                  go,
                                  key: ValueKey('trail-${w.node}'),
                                ),
                                Exam(
                                  w,
                                  lib,
                                  widget.config,
                                  go,
                                  key: ValueKey('exam-${w.node}'),
                                ),
                                settings(),
                              ].indexed)
                                if (i <= 1)
                                  view
                                else if (i == 2)
                                  Padding(
                                    padding: EdgeInsets.all(narrow ? 8 : 20),
                                    child: view,
                                  )
                                else
                                  SingleChildScrollView(
                                    key: PageStorageKey(i),
                                    primary: false,
                                    padding: EdgeInsets.all(narrow ? 14 : 28),
                                    child: view,
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
  Widget sidebar(bool mini, bool drawer) {
    Widget nav(int i) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Tooltip(
        message: mini ? labels[i] : '',
        child: Material(
          color: i == page ? mint : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              if (drawer) Navigator.pop(context);
              go(i);
            },
            child: Container(
              height: 46,
              padding: EdgeInsets.symmetric(horizontal: mini ? 0 : 14),
              child: Row(
                mainAxisAlignment: mini
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Icon(icons[i], size: 21, color: i == page ? accent : muted),
                  if (!mini) ...[
                    const SizedBox(width: 13),
                    Text(
                      labels[i],
                      style: style(
                        14,
                        i == page ? accent : ink,
                        i == page ? bold : FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      width: mini ? 72 : 214,
      padding: EdgeInsets.symmetric(horizontal: mini ? 10 : 16, vertical: 18),
      decoration: BoxDecoration(
        color: surface,
        border: Border(right: BorderSide(color: edge)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(Icons.layers_rounded, color: surface),
              ),
              if (!mini) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'MetaTutor',
                      style: style(21, ink, FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ],
          ),
          const SizedBox(height: 32),
          Expanded(
            child: ListView(
              primary: false,
              children: [
                for (final i in [0, 1, 3, 4]) nav(i),
              ],
            ),
          ),
          nav(5),
          const Divider(),
          Material(
            color: const Color(0xff12273b),
            borderRadius: BorderRadius.circular(13),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () {
                if (drawer) Navigator.pop(context);
                go(2, 1);
              },
              title: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.hub_outlined, color: Color(0xff85e8ce)),
                  if (!mini) ...[
                    const SizedBox(width: 10),
                    Text('知识图谱', style: style(14, Colors.white, bold)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget settings() => Preferences(w, lib, widget.config, widget.commit);
}
