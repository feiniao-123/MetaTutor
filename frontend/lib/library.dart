import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

typedef Data = Map<String, dynamic>;

Future<Data> bridge(Data request, {File? helper, String? profile}) async {
  final exe = File(Platform.resolvedExecutable).parent;
  final binary = helper ?? File('${exe.path}/memory/graph_bridge.exe');
  final proc = await Process.start(
    binary.path,
    [],
    workingDirectory: binary.parent.path,
    environment: {
      'LOCALAPPDATA': profile ?? Platform.environment['LOCALAPPDATA']!,
      'SystemRoot': Platform.environment['SystemRoot']!,
    },
    includeParentEnvironment: false,
  );
  final output = proc.stdout.transform(utf8.decoder).join();
  final errors = proc.stderr.drain<void>();
  proc.stdin.add(utf8.encode(jsonEncode(request)));
  await proc.stdin.close();
  final code = await proc.exitCode;
  await errors;
  if (code != 0) throw StateError('本地记忆服务异常退出 ($code)');
  return jsonDecode(await output) as Data;
}

class Library extends ChangeNotifier {
  Library(this.invoke);
  final Future<Data> Function(Data) invoke;
  Data data = {};
  bool busy = false;
  String error = '';
  String? missing;
  String? focus;
  bool showBasics = false;
  Set<String> pinned = {};
  Set<String> _discussed = {};
  // Visibility is a presentation choice. Keep explicit dependencies available
  // to teaching even when a foundation has been collapsed in the graph.
  List<String> prerequisites(String id) {
    final parents = <String, List<String>>{};
    for (final edge in edges) {
      if (edge['type'] == 'requires' || edge['reason'] == '递进知识') {
        parents.putIfAbsent(edge['to'], () => []).add(edge['from']);
      }
    }
    final seen = {id}, queue = [id];
    for (int i = 0; i < queue.length; i++) {
      for (final key in parents[queue[i]] ?? const <String>[]) {
        if (nodes.containsKey(key) && seen.add(key)) queue.add(key);
      }
    }
    return queue.skip(1).toList();
  }

  bool basic(String id) {
    final n = nodes[id]!;
    return (n['foundation'] == true || n['coveredBy'] != null) &&
        !pinned.contains(id) &&
        !_discussed.contains(id) &&
        n['review'] != true &&
        n['status'] == 'unseen' &&
        n['note'] == '' &&
        (n['history'] as List? ?? []).isEmpty;
  }

  bool visible(String id) => id == focus || showBasics || !basic(id);
  String standing(Data n) => n['review'] == true
      ? '需要补习'
      : n['status'] == 'unseen' &&
            n['level'] != null &&
            n['level'] >= 12 &&
            n['level'] < (data['gradeLevel'] ?? 0)
      ? '专业课参考'
      : n['status'] == 'unseen' && n['prior'] == true
      ? '推定已学'
      : n['status'] == 'unseen' &&
            n['level'] == data['gradeLevel'] &&
            n['level'] != null
      ? '本年级'
      : '';
  String get background {
    final level = data['gradeLevel'] ?? 0;
    final revisit = <String>{
      for (final n in nodes.values)
        if (n['review'] == true) n['name'],
      for (final n in nodes.values)
        if ([
          'needs_review',
          'uncertain',
          'learning',
          'exposed',
        ].contains(n['status']))
          n['name'],
    }.take(10).join('、');
    final prior = level >= 12
        ? '可直接使用四则运算、代数、函数及高中导数的基本概念，不重复从小学知识讲起'
        : level >= 9
        ? '可直接使用四则运算、方程和初中函数'
        : level >= 6
        ? '可直接使用小学四则运算与分数'
        : level >= 3
        ? '可使用基本加减乘除'
        : '仅以本年级之前的知识为起点';
    return '年级推定（未经验证，仅限未标记疑点的知识）· $prior。补习标记、错误记录和学生本轮明确不懂的内容优先于上述推定，须先补对应基础。${revisit.isEmpty ? "" : "需先确认的知识有 $revisit。"}';
  }

  bool project(String? id) => space(id) && nodes[id]?['spaceRole'] == 'project';
  List<Data> get spaceLinks {
    final links = <String, Data>{};
    for (final e in edges) {
      var a = parent(e['from']), b = parent(e['to']);
      if (a == null || b == null || a == b) continue;
      final support = project(a) != project(b);
      if (support && project(a)) (a, b) = (b, a);
      links[([a, b]..sort()).join('/')] = {
        'from': a,
        'to': b,
        'type': support ? 'support' : 'bridge',
      };
    }
    return links.values.toList();
  }

  bool space(String? id) => nodes[id]?['kind'] == 'space';
  String? parent(String? id) => space(id) ? id : nodes[id]?['space'];
  String name(String? id) => nodes[id]?['name'] ?? '未选择';
  String get topic => name(focus);
  List<String> get spaces => nodes.keys.where(space).toList();
  List<String> children(String? id) =>
      nodes.keys.where((k) => k != id && nodes[k]!['space'] == id).toList();
  int? stage;
  Map<String, Data> get nodes =>
      (data['nodes'] as Map? ?? {}).cast<String, Data>();
  List<Data> get edges => (data['edges'] as List? ?? []).cast<Data>();
  List<String?> get tasks => (data['tasks'] as List? ?? []).cast<String?>();
  int get count =>
      nodes.values.where((n) => n['note'].toString().trim().isNotEmpty).length;
  String? task(int i) => i < tasks.length ? tasks[i] : null;
  String note(int i) => nodes[task(i)]?['note'] ?? '';
  void openTask(int i) {
    stage = i;
    focus = task(i);
    notifyListeners();
  }

  void choose(String? key) {
    stage = null;
    focus = key;
    notifyListeners();
  }

  List<String> find(String text) {
    final q = text.trim().toLowerCase();
    return nodes.keys
        .where(
          (k) => [
            k,
            nodes[k]!['name'],
            ...nodes[k]!['aliases'],
            ...?nodes[k]!['details'],
          ].any((v) => v.toString().toLowerCase().contains(q)),
        )
        .toList();
  }

  Data? _initial;
  Future<bool> initialize(Data request) async {
    _initial = request;
    return send('read');
  }

  Future<void> sync(List<Data> chats, {bool partial = false}) async {
    while (busy) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    await send('read', {'chats': chats, if (partial) 'partial': true});
  }

  Future<bool> send(String op, [Data args = const {}]) async {
    if (busy) return false;
    busy = true;
    error = '';
    notifyListeners();
    try {
      final result = await invoke({
        'op': op,
        'rev': data['rev'],
        if (op == 'read' && _initial != null) ..._initial!,
        ...args,
      });
      if (op == 'read' && result['error'] == null) _initial = null;
      if (result['error'] != null) {
        error = result['error'];
        missing = result['missing'];
        if (missing != null) data['rev'] = result['rev'];
        return false;
      }
      missing = null;
      data = result;
      _discussed = {
        for (final keys in (result['dialogs'] as Map? ?? {}).values)
          ...List<String>.from(keys),
      };
      if (op == 'create' || op == 'merge' || op == 'delete') {
        stage = null;
        focus = result['selected'];
      }
      if (stage != null) focus = task(stage!);
      if (stage == null && !nodes.containsKey(focus)) {
        focus = nodes.containsKey(result['entry'])
            ? result['entry']
            : nodes.keys.firstOrNull;
      }
      return true;
    } catch (e) {
      error = '记忆库连接失败，请确认应用目录包含 memory 服务。$e';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
