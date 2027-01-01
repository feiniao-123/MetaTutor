part of 'main.dart';

const events = {
  'apply': '应用通过',
  'explain': '复述通过',
  'seen': '接触',
  'claim': '自述',
  'study': '学习',
  'fail': '未通过',
  'dispute': '存疑',
};
const statuses = {
  'unseen': '待验证',
  'exposed': '接触过',
  'learning': '学习中',
  'practiced': '使用过',
  'understood': '初步理解',
  'verified': '已验证掌握',
  'needs_review': '待复习',
  'uncertain': '待确认',
};
Offset point(Data n) => Offset(n['x'].toDouble(), n['y'].toDouble());

class GraphPage extends StatefulWidget {
  final Library lib;
  final void Function(int) task;
  final List<Data> chats;
  final ValueChanged<Data>? open;
  const GraphPage(
    this.lib,
    this.task, {
    super.key,
    this.chats = const [],
    this.open,
  });
  @override
  State<GraphPage> createState() => _GraphPageState();
}

class _GraphPageState extends State<GraphPage> {
  double yaw = 0, pitch = 0;
  String? lastFocus;
  final surface = GlobalKey();
  String? source, armed;
  Offset? tip;
  Offset local(Offset p) =>
      (surface.currentContext!.findRenderObject() as RenderBox).globalToLocal(
        p,
      );
  void connect(String a, String b) {
    setState(() {
      source = null;
      armed = null;
      tip = null;
    });
    if (a == b ||
        lib.busy ||
        lib.edges.any((e) => e['from'] == a && e['to'] == b)) {
      return;
    }
    lib.send('link', {
      'id': a,
      'target': b,
      'type': 'bridge',
      'reason': '手动关联',
    });
  }

  Library get lib => widget.lib;
  void focus(String k) {
    lib.choose(k);
  }

  Future<void> locate() async {
    String path = '';
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重新定位笔记'),
        content: TextField(
          autofocus: true,
          onChanged: (v) => path = v,
          decoration: const InputDecoration(
            labelText: '粘贴 .md 文件完整路径',
            helperText: '将内容复制到原节点，所选文件保持不变。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, path),
            child: const Text('导入副本'),
          ),
        ],
      ),
    );
    if (chosen != null && chosen.trim().isNotEmpty && mounted) {
      await lib.send('restoreFile', {'id': lib.missing, 'path': chosen});
    }
  }

  Future<void> preview(String id) async {
    final request = lib.invoke({
      'op': 'preview',
      'id': id,
      'rev': lib.data['rev'],
    });
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导师检索预览'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: FutureBuilder<Data>(
              future: request,
              builder: (_, s) {
                if (s.hasError) return const Text('无法读取本地记忆服务');
                final data = s.data;
                if (data == null) return const LinearProgressIndicator();
                if (data['error'] != null) return Text(data['error']);
                String names(String field) => (data[field] as List).isEmpty
                    ? '暂无'
                    : (data[field] as List).map((v) => v[1]).join('、');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    sub('仅从本地记忆库检索，不发给模型。'),
                    const SizedBox(height: 16),
                    title(data['target'][1]),
                    Text('已验证起点 · ${names("anchors")}'),
                    Text('待验证前置 · ${names("gaps")}'),
                    const Divider(height: 28),
                    if (data['references'].isEmpty) sub('暂无引用。编辑笔记后可在此查看。'),
                    for (final ref in data['references']) ...[
                      sub('来源 · ${ref[1]}'),
                      SelectableText(ref[2]),
                      const SizedBox(height: 12),
                    ],
                    if (data['omitted']) sub('受上下文长度限制，部分记录已省略。'),
                  ],
                );
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> form(String op, {Data? edge}) async {
    final id = lib.focus;
    final n = lib.nodes[id];
    final isNode = op == 'create' || op == 'edit';
    final role = SpaceChoice(lib, id);
    final isLink = op == 'link';
    final from = edge?['from'] ?? id;
    final options = lib.nodes.keys.where((k) => k != from).toList();
    String? target = edge?['to'];
    String type = edge?['type'] ?? 'requires';
    String name = op == 'edit' ? n!['name'] : '';
    String body = edge?['reason'] ?? (op == 'edit' ? n!['note'] : '');
    final label = {
      'create': '新建节点',
      'edit': '编辑节点',
      'link': edge == null ? '建立连线' : '编辑连线',
      'merge': '合并节点',
      'delete': '删除节点',
      'unlink': '断开连线',
      'undo': '撤销上次修改',
    }[op]!;
    String message = '';
    bool saving = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) {
          Future<void> submit() async {
            final request = <String, dynamic>{'id': from};
            if (isNode) {
              request.addAll({
                'name': name,
                'note': body,
                if (op == 'edit' && lib.space(id)) ...role.payload,
              });
              if (op == 'create') {
                request.addAll({'x': 340, 'y': 250});
              }
            }
            if (isLink || op == 'merge' || op == 'unlink') {
              if (target == null) {
                change(() => message = '请选择目标节点');
                return;
              }
              request.addAll({'type': type, 'target': target, 'reason': body});
              if (isLink &&
                  edge == null &&
                  lib.edges.any(
                    (e) => e['from'] == from && e['to'] == target,
                  )) {
                change(() => message = '该连线已存在，请在详情中编辑');
                return;
              }
            }
            change(() => saving = true);
            final ok = await lib.send(op, request);
            if (!ctx.mounted) return;
            if (ok) {
              Navigator.pop(ctx);
            } else {
              change(() {
                saving = false;
                message = lib.error;
              });
            }
          }

          return PopScope(
            canPop: !saving,
            child: AlertDialog(
              title: Text(label),
              content: SizedBox(
                width: 470,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isNode) ...[
                        if (op == 'edit' && lib.space(id))
                          role.controls(change),
                        TextFormField(
                          initialValue: name,
                          autofocus: true,
                          maxLength: 80,
                          decoration: const InputDecoration(labelText: '知识名称'),
                          onChanged: (v) => name = v,
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          initialValue: body,
                          minLines: 6,
                          maxLines: 12,
                          decoration: const InputDecoration(
                            labelText: '个人笔记 · Markdown',
                            alignLabelWithHint: true,
                          ),
                          onChanged: (v) => body = v,
                        ),
                      ],
                      if (op == 'merge' || isLink || op == 'unlink') ...[
                        Text(
                          '${lib.nodes[from]!['name']}   →   ${target == null ? '选择目标' : lib.nodes[target]!['name']}',
                        ),
                        const SizedBox(height: 12),
                        if (edge == null)
                          DropdownButtonFormField<String>(
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: op == 'merge' ? '保留的节点' : '目标节点',
                            ),
                            items: [
                              for (final k in options)
                                DropdownMenuItem(
                                  value: k,
                                  child: Text(
                                    lib.nodes[k]!['name'],
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) => change(() => target = v),
                          ),
                        if (isLink) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final k in ['requires', 'bridge'])
                                ChoiceChip(
                                  label: Text(
                                    k == 'requires' ? '前置知识' : '理解路径',
                                  ),
                                  selected: type == k,
                                  onSelected: (_) => change(() => type = k),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          sub(
                            type == 'requires'
                                ? '起点是目标的必要基础，不能形成循环。'
                                : '起点可用来解释目标，掌握后可供导师引用。',
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            initialValue: body,
                            minLines: 2,
                            maxLines: 6,
                            decoration: const InputDecoration(
                              labelText: '为什么这两个知识点有关？',
                            ),
                            onChanged: (v) => body = v,
                          ),
                        ],
                        if (op == 'merge')
                          const Text('原名称和编号会保留为别名，笔记、关联任务、连线与作答记录会转入目标节点。'),
                        if (op == 'unlink') Text('删除关联说明「$body」，保留两个节点及其笔记。'),
                      ],
                      if (op == 'delete') ...[
                        Text(
                          '移除「${n!['name']}」和它的笔记，断开 ${related(id!).length} 条连线。涉及 ${n['history'].length} 条历史记录，记录保留在库中。',
                        ),
                        for (final (i, k) in lib.tasks.indexed)
                          if (k == id) Text('任务「${stages[i].$1}」将解除关联。'),
                        const Text('可在下一次修改前撤销。'),
                      ],
                      if (op == 'undo')
                        const Text('恢复上一次修改前的节点、连线、笔记和布局。只能撤销一步。'),
                      if (message.isNotEmpty)
                        Text(message, style: style(13, Colors.red)),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(ctx),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: saving ? null : submit,
                  child: Text(
                    saving
                        ? '保存中…'
                        : isNode || isLink
                        ? '保存'
                        : label,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Data> related(String id) =>
      lib.edges.where((e) => e['from'] == id || e['to'] == id).toList();

  Widget details(String id) {
    final n = lib.nodes[id]!;
    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: title(n['name'])),
              IconButton(
                tooltip: '编辑节点',
                onPressed: () => form('edit'),
                icon: const Icon(Icons.edit_outlined, size: 19),
              ),
            ],
          ),
          tag(
            lib.standing(n).isNotEmpty
                ? lib.standing(n)
                : statuses[n['status']] ?? '待验证',
          ),
          for (final row in widget.chats)
            if ((lib.data['dialogs']?[row['id']] as List? ?? []).contains(id))
              TextButton.icon(
                icon: const Icon(Icons.forum_outlined, size: 16),
                label: Text('来源对话 · ${row["title"]}'),
                onPressed: () {
                  Navigator.pop(context);
                  widget.open?.call(row);
                },
              ),
          if (n['year'] != null) sub('课程年级 · ${n["year"]}'),
          if (n['details'] != null) sub('相关细项 · ${n["details"].join("、")}'),
          if (n['coveredBy'] != null)
            sub('已归入「${lib.name(n["coveredBy"])}」的基础知识。标记补习可以恢复常显。'),
          if (!lib.space(id))
            TextButton.icon(
              icon: Icon(
                n['review'] == true
                    ? Icons.check_circle_outline
                    : Icons.school_outlined,
              ),
              label: Text(n['review'] == true ? '取消补习标记' : '我还不熟，标记补习'),
              onPressed: lib.busy ? null : () => lib.send('review', {'id': id}),
            ),
          TextButton.icon(
            onPressed: () => preview(id),
            icon: const Icon(Icons.manage_search, size: 18),
            label: const Text('导师检索预览'),
          ),
          if ((n['aliases'] as List).isNotEmpty) ...[
            const SizedBox(height: 8),
            sub('别名 · ${n['aliases'].join('、')}'),
          ],
          const SizedBox(height: 14),
          Divider(height: 28, color: edge),
          Row(
            children: [
              Expanded(child: title('个人笔记')),
              TextButton(
                onPressed: () => form('edit'),
                child: const Text('编辑'),
              ),
            ],
          ),
          if (n['note'].toString().isEmpty)
            sub('选择更新写下你的理解，支持 Markdown 文本。')
          else
            SelectableText(n['note']),
          const SizedBox(height: 10),
          SelectableText('Knowledge/$id.md', style: style(11, muted)),
          Divider(height: 28, color: edge),
          Text('关联 · ${related(id).length}', style: style(15, ink, bold)),
          for (final e in related(id)) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () {
                      Navigator.pop(context);
                      focus(e['from'] == id ? e['to'] : e['from']);
                    },
                    child: Text(
                      '${e['from'] == id ? '→' : '←'} ${lib.nodes[e['from'] == id ? e['to'] : e['from']]!['name']}',
                      style: style(14, accent, bold),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '编辑连线',
                  onPressed: () => form('link', edge: e),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                ),
                IconButton(
                  tooltip: '断开连线',
                  onPressed: () => form('unlink', edge: e),
                  icon: const Icon(Icons.link_off, size: 17),
                ),
              ],
            ),
            sub('${e['type'] == 'requires' ? '前置' : '理解路径'} · ${e['reason']}'),
          ],
          Divider(height: 28, color: edge),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              widget.task(0);
            },
            child: const Text('进入节点答疑 ↗'),
          ),
          sub('学习记录 · ${n['history'].length} 条'),
          for (final h in (n['history'] as List).reversed)
            SelectableText(
              '${h['reason'] != null ? '已撤销 · ' : ''}${events[h['kind']] ?? h['kind']} · ${h['source']}\n${DateTime.fromMillisecondsSinceEpoch((h['at'] * 1000).round()).toString().split('.').first}',
              style: style(13),
            ),
        ],
      ),
      pad: 16,
    );
  }

  Future<void> inspect(String k) async {
    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        child: SizedBox(
          width: 430,
          child: ListenableBuilder(
            listenable: lib,
            builder: (_, _) => SingleChildScrollView(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                  if (lib.nodes.containsKey(k)) details(k),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> findNode() async {
    String query = '';
    final key = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) => AlertDialog(
          title: const Text('查找知识节点'),
          content: SizedBox(
            width: 380,
            height: 360,
            child: Column(
              children: [
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(hintText: '搜索名称或别名'),
                  onChanged: (v) => change(() => query = v),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final k in lib.find(query))
                        ListTile(
                          title: Text(lib.nodes[k]!['name']),
                          onTap: () => Navigator.pop(ctx, k),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (key != null && mounted) {
      if (armed != null) {
        connect(armed!, key);
        return;
      }
      focus(key);
      view(false);
      inspect(key);
    }
  }

  Future<void> menu(Offset location, [String? key]) async {
    if (lib.busy) return;
    if (key != null) focus(key);
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final pos = RelativeRect.fromRect(
      location & const Size(1, 1),
      Offset.zero & overlay.size,
    );
    PopupMenuItem<String> action(String op, IconData icon, String label) =>
        PopupMenuItem(
          value: op,
          height: 40,
          child: Row(
            children: [
              Icon(icon, size: 18, color: op == 'delete' ? Colors.red : accent),
              const SizedBox(width: 12),
              Text(label),
            ],
          ),
        );
    final op = await showMenu<String>(
      context: context,
      position: pos,
      items: [
        if (key != null) ...[
          action('details', Icons.description_outlined, '查看详情'),
          action('edit', Icons.edit_outlined, lib.space(key) ? '编辑空间' : '更新节点'),
          if (!lib.space(key))
            action(
              'review',
              Icons.school_outlined,
              lib.nodes[key]!['review'] == true ? '取消补习标记' : '标记补习',
            ),
          if (!lib.space(key) &&
              (lib.nodes[key]!['compact'] == true ||
                  lib.edges.any(
                    (e) =>
                        e['to'] == key &&
                        (e['reason'] == '递进知识' || e['type'] == 'requires'),
                  )))
            action(
              'compact',
              Icons.layers_outlined,
              lib.nodes[key]!['compact'] == true ? '取消主动收起' : '已学会，收起闲置前置',
            ),
          if (lib.nodes.length > 1)
            action('link', Icons.arrow_outward, '指向其他节点'),
          if (lib.nodes[key]!['folded'] ||
              lib.edges.any((e) => e['to'] == key && e['type'] == 'requires'))
            action(
              'fold',
              Icons.account_tree_outlined,
              lib.nodes[key]!['folded'] ? '展开前置' : '折叠前置',
            ),
          if (lib.nodes.length > 1) action('merge', Icons.merge, '合并节点'),
          action('delete', Icons.delete_outline, '删除节点'),
        ] else ...[
          if (lib.data.isNotEmpty) action('create', Icons.add, '新建节点'),
          action('find', Icons.search, '查找节点'),
          action('read', Icons.refresh, '刷新记忆库'),
        ],
        if (lib.data['undo'] == true) action('undo', Icons.undo, '撤销上次修改'),
      ],
    );
    if (!mounted || op == null) return;
    if (op == 'link') {
      setState(() => armed = key);
      return;
    }
    if (op == 'create') {
      await createNode(context, lib);
      return;
    }
    if (op == 'find') {
      await findNode();
    } else if (op == 'details') {
      await inspect(key!);
    } else if (op == 'read' ||
        op == 'fold' ||
        op == 'review' ||
        op == 'compact') {
      await lib.send(op, {'id': key});
    } else {
      await form(op);
    }
  }

  bool globe = false, expanded = false, neighborhood = false;
  double zoom = 1;
  Offset pan = Offset.zero;
  String? plane;
  bool recenter = true;
  void view(bool overview) {
    setState(() {
      neighborhood = false;
      globe = overview && lib.spaces.isNotEmpty;
      zoom = 1;
      pan = Offset.zero;
      recenter = true;
      source = null;
      tip = null;
    });
  }

  void scale(double ratio, Offset vector) {
    setState(() {
      final next = (zoom * ratio).clamp(.44, 2.4);
      pan = vector - (vector - pan) * (next / zoom);
      zoom = next;
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (ctx, c) {
      final root = lib.parent(lib.focus);
      final overview = globe && lib.spaces.isNotEmpty;
      final center = c.biggest.center(Offset.zero) + const Offset(0, 8);
      final hidden = <String>{};
      void fold(String k) {
        for (final e in lib.edges) {
          if (e['type'] == 'requires' &&
              e['to'] == k &&
              hidden.add(e['from'])) {
            fold(e['from']);
          }
        }
      }

      for (final k in lib.nodes.keys) {
        if (lib.nodes[k]!['folded']) fold(k);
      }
      hidden.remove(lib.focus);
      final localKeys = lib
          .children(root)
          .where((k) => !hidden.contains(k) && (expanded || lib.visible(k)))
          .toList();
      final positions = <String, Offset>{};
      final depth = <String, double>{};
      final edges = <Data>[];
      final external = <String>{};
      final size = math.min(c.maxWidth, c.maxHeight);
      final radiusGlobe = math.max(
        size * .38,
        math.max(245.0, lib.spaces.where(lib.project).length * 54.0),
      );
      if (overview) {
        if (recenter) {
          zoom =
              (math.min(c.maxWidth - 140, c.maxHeight - 185) /
                      (radiusGlobe * 2))
                  .clamp(.44, 1.0);
          recenter = false;
        }
        edges.addAll(lib.spaceLinks);
        final subjects = lib.spaces.where((k) => !lib.project(k)).toList();
        final projects = lib.spaces.where(lib.project).toList();
        final radius = radiusGlobe;
        final placed = <Offset>[];
        // Project both shells with the same rotation. Resolve label collisions
        // within each shell's projected bounds, placing the core first.
        for (final group in [projects, subjects]) {
          final core = identical(group, projects);
          for (final (i, k) in group.indexed) {
            final t = 2.399963 * i + yaw + .83;
            final y = (2 * (i + .5) / group.length - 1) * .91;
            final r = math.sqrt(1 - y * y),
                x = r * math.cos(t),
                z = r * math.sin(t);
            final d = y * math.sin(pitch) + z * math.cos(pitch);
            depth[k] = core ? d * .32 : d;
            final v = Offset(x, y * math.cos(pitch) - z * math.sin(pitch));
            final base = core
                ? (group.length == 1 ? Offset.zero : v * radius * .42)
                : v * radius;
            var best = base;
            double score = double.infinity;
            for (int j = 0; j < 180; j++) {
              final angle = t + j * 2.399963;
              final candidate = j == 0
                  ? base
                  : Offset(math.cos(angle), math.sin(angle)) *
                        radius *
                        (core ? .44 : .99) *
                        (1 - (j % 7) * (core ? .12 : .068));
              double cost = (candidate - base).distance;
              for (final p in placed) {
                final delta = candidate - p;
                cost +=
                    math.max(0.0, 155 - delta.dx.abs()) *
                    math.max(0.0, 119 - delta.dy.abs());
              }
              if (!core &&
                  projects.isNotEmpty &&
                  candidate.distance < radius * .56) {
                continue;
              }
              if (cost < score) {
                score = cost;
                best = candidate;
              }
              if (score == 0) break;
            }
            positions[k] = best;
            placed.add(best);
          }
        }
      } else {
        final nodes = <String>[?root, ...localKeys];
        final inside = nodes.toSet();
        for (final e in lib.edges) {
          final a = e['from'] as String, b = e['to'] as String;
          if (inside.contains(a) && inside.contains(b)) {
            edges.add(e);
            continue;
          }
          if (inside.contains(a) && lib.parent(b) != root && lib.visible(b)) {
            external.add(b);
            edges.add(e);
          }
          if (inside.contains(b) && lib.parent(a) != root && lib.visible(a)) {
            external.add(a);
            edges.add(e);
          }
        }
        if (neighborhood && lib.focus != null) {
          final anchor = lib.focus!;
          // Include hidden foundations and all cross-space links in the focused view.
          edges
            ..clear()
            ..addAll(related(anchor));
          final neighbors = <String>{
            for (final e in edges) e['from'] == anchor ? e['to'] : e['from'],
          }.toList();
          external.addAll(neighbors.where((k) => lib.parent(k) != root));
          positions[anchor] = Offset.zero;
          final radius = math.max(218.0, neighbors.length * 36.0);
          for (final (i, k) in neighbors.indexed) {
            final theta = math.pi * 2 * i / neighbors.length;
            positions[k] = Offset(math.cos(theta), math.sin(theta)) * radius;
          }
          if (recenter || lastFocus != anchor) {
            zoom =
                (math.min(c.maxWidth - 96, c.maxHeight - 190) /
                        (radius * 2 + 96))
                    .clamp(.44, 1.08);
            pan = Offset.zero;
            recenter = false;
          }
        } else {
          // Course order follows a continuous path across alternating rows.
          final cols = math.min(
            5,
            math.max(2, math.sqrt(nodes.length * 1.3).ceil()),
          );
          final rows = (nodes.length / cols).ceil();
          for (final (i, k) in nodes.indexed) {
            final row = i ~/ cols,
                col = row.isEven ? i % cols : cols - 1 - i % cols;
            positions[k] = Offset(
              (col - (cols - 1) * .5) * 238,
              (row - (rows - 1) * .5) * 196,
            );
          }
          for (final (i, k) in external.indexed) {
            positions[k] = Offset(
              (cols + 1) * 119 + 44,
              (i - (external.length - 1) * .5) * 196,
            );
          }
          if (plane != root ||
              recenter ||
              lastFocus != lib.focus && positions.containsKey(lib.focus)) {
            final p = positions[lib.focus] ?? Offset.zero;
            final outside =
                (p * zoom + pan).dx.abs() > center.dx - 75 ||
                (p * zoom + pan).dy.abs() > center.dy - 125;
            if (plane != root || recenter || outside) {
              if (plane != root || recenter) {
                zoom = math.min(
                  1.0,
                  math.max(.85, (c.maxWidth - 32) / (238 * cols)),
                );
              }
              pan = Offset.zero;
              if ((p * zoom).dx.abs() > center.dx - 65 ||
                  (p * zoom).dy.abs() > center.dy - 122) {
                pan = -p * zoom;
              }
            }
            plane = root;
            recenter = false;
          }
        }
        lastFocus = lib.focus;
      }
      final displayed = overview
          ? edges
          : planarEdges(positions, edges, lib.focus);
      final spots = {
        for (final e in positions.entries) e.key: center + pan + e.value * zoom,
      };
      final keys = spots.keys.toList()
        ..sort((a, b) => (depth[a] ?? 0).compareTo(depth[b] ?? 0));
      void jump(String k) {
        if (armed != null) {
          connect(armed!, k);
          return;
        }
        focus(k);
        view(false);
      }

      Widget vertex(String k) {
        final portal = external.contains(k);
        final highlight = k == lib.focus || overview && k == root;
        final color = overview && lib.project(k)
            ? const Color(0xffffbd76)
            : highlight
            ? const Color(0xffffcc84)
            : portal
            ? const Color(0xffcfb5ff)
            : lib.space(k)
            ? const Color(0xff72eddb)
            : const Color(0xffacd6ff);
        final pos = spots[k]!;
        final factor = zoom * (overview ? 0.89 + .16 * depth[k]! : 1);
        final r = overview ? 31.0 : 25.0;
        return Positioned(
          key: ValueKey(k),
          left: pos.dx - 75 * factor,
          top: pos.dy - r * factor,
          width: 150 * factor,
          height: 118 * factor,
          child: FittedBox(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 150,
              height: 118,
              child: Opacity(
                opacity: overview ? 0.81 + .18 * depth[k]! : 1,
                child: Column(
                  children: [
                    Tooltip(
                      message: portal
                          ? '前往 ${lib.name(lib.parent(k))} · ${lib.name(k)}'
                          : lib.name(k),
                      child: GestureDetector(
                        onTapUp: (d) {
                          if (overview || portal || armed != null) {
                            jump(k);
                          } else {
                            menu(d.globalPosition, k);
                          }
                        },
                        onSecondaryTapUp: (d) => menu(d.globalPosition, k),
                        onPanStart: overview || portal
                            ? null
                            : (d) => setState(() {
                                source = k;
                                tip = local(d.globalPosition);
                              }),
                        onPanUpdate: overview || portal
                            ? null
                            : (d) =>
                                  setState(() => tip = local(d.globalPosition)),
                        onPanCancel: () => setState(() => source = null),
                        onPanEnd: overview || portal
                            ? null
                            : (_) {
                                for (final j in keys) {
                                  if (j != k &&
                                      tip != null &&
                                      (spots[j]! - tip!).distance < 58 * zoom) {
                                    connect(k, j);
                                    return;
                                  }
                                }
                                setState(() => source = null);
                              },
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: r * 2,
                                height: r * 2,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: color,
                                    width: highlight ? 2 : 1,
                                  ),
                                  gradient: RadialGradient(
                                    center: const Alignment(-.42, -.52),
                                    radius: 1.1,
                                    colors: [
                                      color,
                                      Color.lerp(
                                        color,
                                        const Color(0xff122443),
                                        .65,
                                      )!,
                                      const Color(0xff091829),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: color.withValues(
                                        alpha: highlight ? 0.36 : .18,
                                      ),
                                      blurRadius: 19,
                                      spreadRadius: 3,
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  portal
                                      ? Icons.open_in_new
                                      : lib.project(k)
                                      ? Icons.rocket_launch_outlined
                                      : lib.space(k)
                                      ? Icons.auto_awesome
                                      : lib.basic(k)
                                      ? Icons.check
                                      : Icons.school_outlined,
                                  color: Colors.white,
                                  size: r * .85,
                                ),
                              ),
                              const SizedBox(height: 6),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(0xef102339),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  child: Text(
                                    lib.name(k),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: style(14, Colors.white, bold),
                                  ),
                                ),
                              ),
                              if (overview || portal)
                                Text(
                                  portal
                                      ? '↗ ${lib.name(lib.parent(k))}'
                                      : '${lib.project(k) ? '项目' : '学科'} · ${lib.children(k).length} 个节点',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: style(11, color),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const RadialGradient(
            radius: .84,
            colors: [Color(0xff18455a), Color(0xff09182a)],
          ),
        ),
        child: Listener(
          onPointerSignal: (e) {
            if (e is PointerScrollEvent) {
              scale(
                math.exp(-e.scrollDelta.dy * .0018),
                e.localPosition - center,
              );
            }
          },
          child: Stack(
            key: surface,
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (d) => setState(() {
                    if (overview) {
                      yaw += d.delta.dx * .009;
                      pitch -= d.delta.dy * .009;
                    } else {
                      pan += d.delta;
                    }
                  }),
                  onTapUp: (d) => menu(d.globalPosition),
                  onSecondaryTapUp: (d) => menu(d.globalPosition),
                  child: CustomPaint(painter: Sky()),
                ),
              ),
              if (overview)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: Orbit(
                        center + pan,
                        radiusGlobe * zoom,
                        yaw,
                        pitch,
                      ),
                    ),
                  ),
                ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: Connections(
                      spots,
                      displayed,
                      overview ? root : lib.focus,
                      half: Size.square((overview ? 31 : 25) * zoom),
                      dark: true,
                    ),
                  ),
                ),
              ),
              for (final k in keys) vertex(k),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: ColoredBox(
                  color: const Color(0xf10b2034),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: overview ? '返回当前空间' : '全部空间',
                        onPressed: () => view(!overview),
                        icon: Icon(
                          overview ? Icons.arrow_back : Icons.public,
                          color: starText,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          overview
                              ? '全部空间'
                              : neighborhood
                              ? '关联 · ${lib.topic}'
                              : lib.name(root),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style(15, starText, bold),
                        ),
                      ),
                      if (!overview && lib.focus != null)
                        IconButton(
                          tooltip: neighborhood ? '返回空间全图' : '只看当前节点的全部关联',
                          onPressed: () => setState(() {
                            neighborhood = !neighborhood;
                            recenter = true;
                          }),
                          icon: Icon(
                            neighborhood ? Icons.grid_view : Icons.hub_outlined,
                            color: neighborhood
                                ? const Color(0xffffce86)
                                : starText,
                          ),
                        ),
                      if (!overview && !lib.showBasics && !neighborhood)
                        IconButton(
                          tooltip: expanded ? '收起基础知识' : '展开基础知识',
                          onPressed: () => setState(() {
                            expanded = !expanded;
                            recenter = true;
                          }),
                          icon: Icon(
                            expanded
                                ? Icons.layers_clear_outlined
                                : Icons.layers_outlined,
                            color: starText,
                          ),
                        ),
                      IconButton(
                        tooltip: '查找节点',
                        onPressed: findNode,
                        icon: const Icon(Icons.search, color: starText),
                      ),
                      IconButton(
                        tooltip: '新建知识',
                        onPressed: () async {
                          await createNode(context, lib);
                          if (mounted) view(false);
                        },
                        icon: const Icon(Icons.add, color: starText),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                right: 0,
                left: 0,
                child: ColoredBox(
                  color: const Color(0xf10b2034),
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          armed != null
                              ? '请选择连线目标'
                              : overview
                              ? '球面学科 → 球内项目 · 拖动旋转 · 滚轮缩放'
                              : '显示 ${displayed.length} / ${edges.length} 条关系 · 滚轮缩放 · 右上角查看全部关联',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style(12, starText),
                        ),
                      ),
                      IconButton(
                        tooltip: '缩小',
                        icon: const Icon(Icons.remove, color: starText),
                        onPressed: () => scale(.8, Offset.zero),
                      ),
                      TextButton(
                        onPressed: () => view(overview),
                        child: Text(
                          '${(zoom * 100).round()}%',
                          style: style(12, starText),
                        ),
                      ),
                      IconButton(
                        tooltip: '放大',
                        icon: const Icon(Icons.add, color: starText),
                        onPressed: () => scale(1.25, Offset.zero),
                      ),
                    ],
                  ),
                ),
              ),
              if (source != null && tip != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: Connections(
                        {...spots, 'cursor': tip!},
                        [
                          {'from': source, 'to': 'cursor'},
                        ],
                        source,
                        dark: true,
                        half: Size.zero,
                      ),
                    ),
                  ),
                ),
              if (lib.busy) const LinearProgressIndicator(),
              if (lib.error.isNotEmpty)
                Positioned(
                  left: 8,
                  bottom: 8,
                  right: 8,
                  child: panel(
                    Column(
                      children: [
                        Text(
                          lib.error,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Wrap(
                          children: [
                            if (lib.missing != null) ...[
                              TextButton(
                                onPressed: locate,
                                child: const Text('重新定位'),
                              ),
                              TextButton(
                                onPressed: () => lib.send('restoreFile', {
                                  'id': lib.missing,
                                }),
                                child: const Text('恢复笔记'),
                              ),
                            ],
                            TextButton(
                              onPressed: () => lib.send('read'),
                              child: const Text('刷新'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    pad: 10,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

const starText = Color(0xffdef4ed);

class Orbit extends CustomPainter {
  final Offset center;
  final double radius, yaw, pitch;
  Orbit(this.center, this.radius, this.yaw, this.pitch);
  @override
  void paint(Canvas c, Size size) {
    c.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x180f485e), Color(0x30057f91), Color(0x5558c4d2)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    c.drawCircle(
      center,
      radius * .46,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x39f1964c), Color(0x07f1964c)],
        ).createShader(Rect.fromCircle(center: center, radius: radius * .46)),
    );
    c.drawCircle(
      center,
      radius * .46,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x55ffbe76),
    );
    Offset at(double t, double b) {
      final y = math.sin(b), z = math.sin(t + yaw) * math.cos(b);
      return center +
          Offset(
                math.cos(t + yaw) * math.cos(b),
                y * math.cos(pitch) - z * math.sin(pitch),
              ) *
              radius;
    }

    final pen = Paint()
      ..color = const Color(0x355cd5ce)
      ..style = PaintingStyle.stroke;
    for (int i = 0; i < 10; i++) {
      final ring = Path(), meridian = Path();
      for (int j = 0; j <= 100; j++) {
        final a = at(j * math.pi / 50, (i - 5) * math.pi / 10),
            b = at(i * math.pi / 10, j * math.pi / 50);
        if (j == 0) {
          ring.moveTo(a.dx, a.dy);
          meridian.moveTo(b.dx, b.dy);
        } else {
          ring.lineTo(a.dx, a.dy);
          meridian.lineTo(b.dx, b.dy);
        }
      }
      c.drawPath(ring, pen);
      c.drawPath(meridian, pen);
    }
  }

  @override
  bool shouldRepaint(Orbit old) =>
      old.center != center ||
      old.radius != radius ||
      old.pitch != pitch ||
      old.yaw != yaw;
}

class Sky extends CustomPainter {
  @override
  void paint(Canvas c, Size size) {
    final rng = math.Random(42);
    for (int i = 0; i < 240; i++) {
      c.drawCircle(
        Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height),
        rng.nextDouble() * 1.3,
        Paint()..color = const Color(0x507bc3d5),
      );
    }
    for (int i = 1; i < 5; i++) {
      c.drawCircle(
        size.center(Offset.zero),
        size.shortestSide * i * .18,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0x147ac3dd),
      );
    }
  }

  @override
  bool shouldRepaint(Sky old) => false;
}

/// Keep the actual graph intact. Prefer the active node and short edges.
/// Suppress segments passing through unrelated labels or selected segments.
List<Data> planarEdges(
  Map<String, Offset> points,
  List<Data> edges,
  String? focus,
) {
  final result = <Data>[];
  double score(Data e) =>
      (e['from'] == focus || e['to'] == focus ? 0 : 100000) +
      (points[e['from']]! - points[e['to']]!).distance;
  final sorted =
      edges
          .where(
            (e) => points.containsKey(e['from']) && points.containsKey(e['to']),
          )
          .toList()
        ..sort((a, b) => score(a).compareTo(score(b)));
  double cross(Offset a, Offset b) => a.dx * b.dy - a.dy * b.dx;
  for (final e in sorted) {
    final a = points[e['from']]!, b = points[e['to']]!, ab = b - a;
    if (ab.distance < 1) continue;
    bool blocked = false;
    for (final p in points.values) {
      if (p == a || p == b) continue;
      final ap = p - a;
      final t = ((ap.dx * ab.dx + ap.dy * ab.dy) / ab.distanceSquared).clamp(
        0.0,
        1.0,
      );
      if ((ap - ab * t).distance < 103) {
        blocked = true;
        break;
      }
    }
    if (blocked) continue;
    for (final edge in result) {
      final c = points[edge['from']]!, d = points[edge['to']]!;
      if ((a == c && b == d) || (a == d && b == c)) {
        blocked = true;
        break;
      }
      if (a == c || a == d || b == c || b == d) continue;
      if (cross(ab, c - a) * cross(ab, d - a) <= 0 &&
          cross(d - c, a - c) * cross(d - c, b - c) <= 0 &&
          Rect.fromPoints(
            a,
            b,
          ).inflate(1).overlaps(Rect.fromPoints(c, d).inflate(1))) {
        blocked = true;
        break;
      }
    }
    if (!blocked) result.add(e);
  }
  return result;
}

class Connections extends CustomPainter {
  final Map<String, Offset> positions;
  final List<Data> edges;
  final String? selected;
  final Size half;
  final bool dark;
  Connections(
    this.positions,
    this.edges,
    this.selected, {
    this.dark = false,
    this.half = const Size(84, 30),
  });
  @override
  void paint(Canvas canvas, Size size) {
    for (final e in edges) {
      final a = positions[e['from']], b = positions[e['to']];
      if (a == null || b == null || (a - b).distance < 1) continue;
      final v = (b - a) / (b - a).distance;
      final p = Paint()
        ..color = e['type'] == 'support'
            ? const Color(0xffefb773)
            : e['from'] == selected || e['to'] == selected
            ? (dark ? const Color(0xffffce86) : accent)
            : const Color(0xff95b7bc)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      final stop =
          b -
          v *
              (dark
                  ? half.width
                  : math.min(
                      half.width / v.dx.abs(),
                      half.height / v.dy.abs(),
                    ));
      if (e['type'] == 'bridge') {
        for (double i = 0; i < (stop - a).distance; i += 13) {
          canvas.drawLine(a + v * i, a + v * (i + 6), p);
        }
      } else {
        canvas.drawLine(a, stop, p);
      }
      final side = Offset(v.dy, -v.dx);
      for (final sign in [-1, 1]) {
        canvas.drawLine(stop, stop - v * 10 + side * (sign * 5.0), p);
      }
    }
  }

  @override
  bool shouldRepaint(Connections old) => true;
}
