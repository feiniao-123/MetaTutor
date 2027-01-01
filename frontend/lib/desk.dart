part of 'main.dart';

Future<void> createNode(BuildContext context, Library lib) async {
  final role = SpaceChoice(lib);
  var space = lib.spaces.isEmpty;
  String? parent = lib.parent(lib.focus) ?? lib.spaces.firstOrNull;
  String name = '', note = '', error = '';
  bool saving = false;
  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => AlertDialog(
        title: const Text('新建知识'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final value in [true, false])
                      ChoiceChip(
                        selected: space == value,
                        label: Text(value ? '空间知识' : '小块知识'),
                        onSelected: (_) => update(() => space = value),
                      ),
                  ],
                ),
                if (space) role.controls(update) else sub('将一个具体概念归入已有空间。'),
                if (!space)
                  DropdownButton<String>(
                    value: parent,
                    isExpanded: true,
                    hint: const Text('请先创建空间'),
                    items: [
                      for (final k in lib.spaces)
                        DropdownMenuItem(value: k, child: Text(lib.name(k))),
                    ],
                    onChanged: (v) => update(() => parent = v),
                  ),
                TextField(
                  autofocus: true,
                  maxLength: 80,
                  onChanged: (v) => name = v.trim(),
                  decoration: InputDecoration(labelText: '名称'),
                ),
                TextField(
                  onChanged: (v) => note = v,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: '个人笔记（可选）'),
                ),
                if (error.isNotEmpty) Text(error, style: style(13, Colors.red)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    if (name.isEmpty || !space && parent == null) {
                      update(() => error = '请填写名称并选择所属空间');
                      return;
                    }
                    update(() => saving = true);
                    final ok = await lib.send('create', {
                      if (space) ...role.payload,
                      'kind': space ? 'space' : 'concept',
                      'space': parent,
                      'name': name,
                      'note': note,
                      'x': 110,
                      'y': 95,
                    });
                    if (!ctx.mounted) return;
                    if (ok) {
                      Navigator.pop(ctx);
                    } else {
                      update(() {
                        saving = false;
                        error = lib.error.isEmpty ? '记忆库正忙，请重试' : lib.error;
                      });
                    }
                  },
            child: const Text('创建'),
          ),
        ],
      ),
    ),
  );
}

class NodeLayout extends StatefulWidget {
  final Library lib;
  final Widget child;
  const NodeLayout(this.lib, this.child, {super.key});
  @override
  State<NodeLayout> createState() => _NodeLayoutState();
}

class _NodeLayoutState extends State<NodeLayout> {
  bool collapsed = false;
  String query = '';
  final closed = <String>{};
  Library get lib => widget.lib;
  Widget shelf(bool pop, StateSetter change) {
    final result = lib.find(query).toSet();
    Widget tile(String k, bool group) => Material(
      color: k == lib.focus ? mint : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.only(left: group ? 6 : 21, right: 2),
        title: Text(
          lib.name(k),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: style(
            13,
            k == lib.focus ? accent : ink,
            group || k == lib.focus ? bold : FontWeight.w500,
          ),
        ),
        leading: Icon(
          group ? Icons.folder_outlined : Icons.circle_outlined,
          size: group ? 18 : 11,
          color: group ? accent : muted,
        ),
        minLeadingWidth: 12,
        horizontalTitleGap: 8,
        trailing: group
            ? IconButton(
                icon: Icon(
                  closed.contains(k) ? Icons.expand_more : Icons.expand_less,
                  size: 18,
                ),
                onPressed: () => change(() {
                  if (!closed.remove(k)) closed.add(k);
                }),
              )
            : null,
        onTap: () {
          lib.choose(k);
          if (pop) Navigator.pop(context);
        },
      ),
    );
    return ColoredBox(
      color: surface,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: title('知识目录')),
                IconButton(
                  tooltip: '新建知识',
                  onPressed: () => createNode(context, lib),
                  icon: const Icon(Icons.add),
                ),
                if (!pop)
                  IconButton(
                    tooltip: '收起目录',
                    onPressed: () => change(() => collapsed = true),
                    icon: const Icon(Icons.first_page),
                  ),
              ],
            ),
            TextFormField(
              initialValue: query,
              onChanged: (v) => change(() => query = v),
              decoration: InputDecoration(
                isDense: true,
                hintText: '搜索节点或细项',
                prefixIcon: Icon(Icons.search, size: 17),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                primary: false,
                children: [
                  for (final p in lib.spaces) ...[
                    if (result.contains(p) ||
                        lib.children(p).any(result.contains))
                      tile(p, true),
                    if (!closed.contains(p) || query.isNotEmpty)
                      for (final k
                          in lib
                              .children(p)
                              .where(
                                (k) =>
                                    result.contains(k) &&
                                    (query.isNotEmpty || lib.visible(k)),
                              ))
                        tile(k, false),
                  ],
                  for (final k in result.where((k) => lib.parent(k) == null))
                    tile(k, false),
                  if (result.isEmpty) sub('暂无匹配节点'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (ctx, c) {
      final small = c.maxWidth < 720;
      final button = IconButton(
        tooltip: '知识目录',
        onPressed: () {
          if (small) {
            showDialog(
              context: context,
              builder: (ctx) => Dialog(
                child: SizedBox(
                  width: 300,
                  child: StatefulBuilder(
                    builder: (_, update) => shelf(true, update),
                  ),
                ),
              ),
            );
          } else {
            setState(() => collapsed = false);
          }
        },
        icon: const Icon(Icons.menu_open),
      );
      return Row(
        children: [
          if (!small && !collapsed)
            SizedBox(width: 218, child: shelf(false, setState)),
          Expanded(
            child: Column(
              children: [
                if (small || collapsed)
                  Row(
                    children: [
                      button,
                      Expanded(
                        child: Text(lib.topic, overflow: TextOverflow.ellipsis),
                      ),
                      IconButton(
                        tooltip: '新建知识',
                        onPressed: () => createNode(ctx, lib),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                if (lib.busy) const LinearProgressIndicator(minHeight: 2),
                if (lib.error.isNotEmpty)
                  TextButton(
                    onPressed: () => lib.send('read'),
                    child: Text('${lib.error} · 刷新'),
                  ),
                Expanded(
                  child: lib.nodes.containsKey(lib.focus)
                      ? widget.child
                      : Center(child: sub(lib.busy ? '加载知识目录…' : '请选择或创建知识节点')),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class Desk extends StatelessWidget {
  final Workspace w;
  final Library lib;
  final ValueChanged<int> go;
  final ValueChanged<Data> open, remove;
  const Desk(this.w, this.lib, this.go, this.open, this.remove, {super.key});
  @override
  Widget build(BuildContext context) {
    final id = lib.focus!;
    final n = lib.nodes[id]!;
    final rows = w.chats.where(
      (r) =>
          r['node'] == id &&
          ((r['messages'] as List).isNotEmpty || r['draft'] != ''),
    );
    final practice = recentPractice(w, id);
    final step = w.step;
    final children = lib.children(id).where(lib.visible).toList();
    return ListView(
      key: PageStorageKey(id),
      primary: false,
      padding: const EdgeInsets.all(20),
      children: [
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              tag(
                lib.space(id)
                    ? '${lib.project(id) ? '项目' : '学科'}空间 · ${children.length} 个节点'
                    : '${lib.name(lib.parent(id))}  /  ${lib.standing(n).isNotEmpty ? lib.standing(n) : statuses[n["status"]] ?? "待验证"}',
              ),
              const SizedBox(height: 12),
              Text(lib.topic, style: style(27, ink, bold)),
              if (lib.project(id))
                Wrap(
                  spacing: 6,
                  children: [
                    for (final link in lib.spaceLinks.where(
                      (e) => e['type'] == 'support' && e['to'] == id,
                    ))
                      ActionChip(
                        avatar: const Icon(Icons.school_outlined, size: 16),
                        label: Text(lib.name(link['from'])),
                        onPressed: () => lib.choose(link['from']),
                      ),
                  ],
                ),
              if (n['details'] != null)
                sub('课程参考 · ${n["year"]}　${n["details"].join("、")}'),
              if (n['coveredBy'] != null)
                sub('已归入「${lib.name(n["coveredBy"])}」的前置知识，可随时标记补习。'),
              if (n['note'] != '') SelectableText(n['note']),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => go(1),
                    icon: const Icon(Icons.forum_outlined, size: 17),
                    label: const Text('导师答疑'),
                  ),
                  OutlinedButton(
                    onPressed: () => go(3),
                    child: const Text('学习路径'),
                  ),
                  OutlinedButton(
                    onPressed: () => go(4),
                    child: const Text('专项练习'),
                  ),
                  TextButton(onPressed: () => go(2), child: const Text('查看图谱')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (practice.isNotEmpty) ...[
          panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title('最近练习'),
                for (final paper in practice)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text('${paper["小节"]} · ${paper["得分"]} 分'),
                    subtitle: sub(
                      (paper['错题'] as List).isEmpty
                          ? '本次全部答对，建议换个情境复测'
                          : '复盘误选 · 最多展示三道',
                    ),
                    children: [
                      for (final q in paper['错题'])
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: TeachingText(q['题目']),
                          subtitle: TeachingText(
                            '你的选择：${q["误选"]}\n参考答案：${q["参考"]}',
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (children.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            children: [
              for (final k in children)
                ActionChip(
                  label: Text(lib.name(k)),
                  onPressed: () => lib.choose(k),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(
                step == null ? '学习目标' : '${step["phase"]} · ${step["title"]}',
              ),
              const SizedBox(height: 8),
              sub(step?['goal'] ?? '说明你想解决的问题，让导师为这个节点制定学习路径。'),
              TextButton(
                onPressed: () => go(3),
                child: Text(step == null ? '制定路径' : '继续学习 →'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title('节点对话'),
              const SizedBox(height: 8),
              if (rows.isEmpty) sub('还没有对话。向导师提出第一个问题。'),
              for (final r in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r['title']),
                  onTap: () => open(r),
                  trailing: IconButton(
                    tooltip: '删除对话',
                    onPressed:
                        (r['messages'] as List).any((m) => m['pending'] == true)
                        ? null
                        : () => remove(r),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class SpaceChoice {
  final Library lib;
  final String? id;
  late bool project = lib.project(id);
  late final selected = <String>{
    for (final e in lib.edges)
      if (e['projectLink'] == true && e['to'] == id) e['from'],
  };
  SpaceChoice(this.lib, [this.id]);
  Data get payload => {
    'spaceRole': project ? 'project' : 'subject',
    'subjects': project ? selected.toList() : [],
  };
  Widget controls(StateSetter update) {
    final inferred = <String>{
      for (final e in lib.edges)
        if (id != null && e['projectLink'] != true)
          if (lib.parent(e['to']) == id && lib.parent(e['from']) != null)
            lib.parent(e['from'])!
          else if (lib.parent(e['from']) == id && lib.parent(e['to']) != null)
            lib.parent(e['to'])!,
    };
    final subjects = lib.spaces.where((k) => k != id && !lib.project(k));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            for (final p in [false, true])
              ChoiceChip(
                label: Text(p ? '项目空间' : '基础学科'),
                selected: project == p,
                onSelected: (_) => update(() => project = p),
              ),
          ],
        ),
        sub(project ? '位于球内。选择支撑学科，箭头从学科指向项目。' : '位于球面，可为多个项目提供基础知识。'),
        if (project && subjects.any(inferred.contains))
          sub('已有知识连线的学科会自动指向本项目，取消手动选择仍保留原连线。'),
        if (project)
          Wrap(
            spacing: 6,
            children: [
              for (final k in subjects)
                FilterChip(
                  label: Text(
                    lib.name(k) + (inferred.contains(k) ? ' · 已关联' : ''),
                  ),
                  selected: selected.contains(k),
                  onSelected: (v) => update(() {
                    if (v) {
                      selected.add(k);
                    } else {
                      selected.remove(k);
                    }
                  }),
                ),
              if (subjects.isEmpty) sub('暂时没有可选学科，可稍后编辑项目补充。'),
            ],
          ),
        const SizedBox(height: 10),
      ],
    );
  }
}
