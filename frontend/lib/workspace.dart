import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

const stages = [
  (
    '位置与速度',
    '先画出小车在一秒内的位移，再用速度和时间核对。',
    '小车从 2 米处出发，以每秒 3 米匀速运动，2 秒后在哪里？',
    '8 米。位移为 3 × 2 = 6 米，再加上初始位置。',
  ),
  (
    '位置预测',
    '根据上一次的位置和速度，预测下一时刻的小车位置。',
    '上次测得位置为 8 米，速度为每秒 2 米。若保持速度，半秒后预计在哪里？',
    '9 米。半秒内小车前进 1 米。',
  ),
  (
    '加权平均',
    '比较预测值和测量值，理解两者的可信程度如何影响估计。',
    '预测位置为 10 米，测量位置为 12 米。两者按 3 ∶ 1 加权，估计位置是多少？',
    '10.5 米。预测占四分之三，测量占四分之一。',
  ),
  (
    '观测修正',
    '用观测值和预测值的差，修正原有判断。',
    '预测位置为 10 米，实测为 14 米，修正增益为 0.25。修正后在哪里？',
    '11 米。修正量为 (14 − 10) × 0.25 = 1 米。',
  ),
  (
    '卡尔曼滤波',
    '把预测和修正串起来，分析传感器噪声变化的影响。',
    '在一维直接测量位置的模型中，预测误差方差不变，测量误差方差增大，测量权重怎么变？',
    '测量权重减小。此时测量的不确定性增加，应当更依赖预测。',
  ),
];
const project = '小车定位与卡尔曼滤波';

class Workspace extends ChangeNotifier {
  Workspace([this.file]);
  final File? file;
  final jobs = ValueNotifier<Map<Object, String>>({});
  void progress(Object key, [String? label]) {
    final copy = {...jobs.value};
    if (label == null) {
      copy.remove(key);
    } else {
      copy[key] = label;
    }
    jobs.value = copy;
  }

  final done = <int>{0, 1};
  final notes = <int, String>{};
  final drafts = <int, String>{};
  final questions = <int, List<String>>{};
  final answers = <int, String>{};
  final chats = <Map<String, dynamic>>[];
  String? active, grade, node;
  final plans = <String, dynamic>{};
  final versions = <String, List<Map<String, dynamic>>>{};
  List<Map<String, dynamic>> archived(String id) => versions[id] ?? [];
  void replacePlan(String id, Map<String, dynamic> next) {
    final history = versions.putIfAbsent(id, () => []);
    history.removeWhere((p) => p['id'] == next['id']);
    final current = plans[id];
    if (current != null && current['id'] != next['id']) {
      history.insert(0, current);
    }
    plans[id] = next;
  }

  // Keep the source node of each record so undo can restore both histories.
  bool reconcile(Map<String, Map<String, dynamic>> nodes) {
    final redirect = <String, String>{
      for (final e in nodes.entries)
        for (final a in e.value['aliases'] ?? [])
          if (!nodes.containsKey(a)) a: e.key,
    };
    bool dirty = false;
    for (final r in [...quizzes, ...chats]) {
      final origin = r['originNode'] ?? r['node'];
      final target = redirect[origin] ?? origin;
      if (origin != null && nodes.containsKey(target) && target != r['node']) {
        r['originNode'] = origin;
        r['node'] = target;
        dirty = true;
      }
    }
    for (final id in plans.keys.toList()) {
      for (final p in [plans[id], ...archived(id)]) {
        final origin = p['originNode'] ?? id;
        final target = redirect[origin] ?? origin;
        if (id == target || !nodes.containsKey(target)) continue;
        dirty = true;
        p['originNode'] = origin;
        if (plans[id] == p) {
          plans.remove(id);
          if (archived(id).isNotEmpty) plans[id] = archived(id).removeAt(0);
        } else {
          archived(id).remove(p);
        }
        if (plans[target] == null) {
          plans[target] = p;
        } else {
          versions.putIfAbsent(target, () => []).add(p);
        }
      }
    }
    return dirty;
  }

  Map<String, dynamic>? get plan => plans[node];
  Map<String, dynamic>? get step =>
      plan == null ? null : plan!['steps'][plan!['index']];
  Map<String, dynamic> conversation(String id) {
    node = id;
    return chats
            .where((c) => c['node'] == id && c['id'] == active)
            .firstOrNull ??
        chats.where((c) => c['node'] == id).firstOrNull ??
        newChat(0);
  }

  bool reviewAnswers = true;
  String appearance = 'system';
  int palette = 0;
  bool showBasics = false,
      detect = true,
      webSearch = true,
      zhihu = false,
      enterSend = true;
  double fontScale = 1;
  String mcpPath = '', mcpArgs = '[]';
  final checks = <String>{};
  final quizzes = <Map<String, dynamic>>[];
  Map<String, dynamic> newChat(int stage) {
    final row = <String, dynamic>{
      'id': '${DateTime.now().microsecondsSinceEpoch}-${chats.length}',
      'stage': stage,
      'node': node,
      'draft': '',
      'messages': <dynamic>[],
      'title': '新对话',
    };
    chats.insert(0, row);
    active = row['id'];
    return row;
  }

  String error = '';
  int get next => List.generate(
    stages.length,
    (i) => i,
  ).firstWhere((i) => !done.contains(i), orElse: () => stages.length - 1);
  // Reject incomplete nested data before building any page or rotating backups.
  void _validateRecords() {
    for (final p in [...plans.values, for (final v in versions.values) ...v]) {
      final steps = List<Map<String, dynamic>>.from(p['steps']);
      if (steps.isEmpty) throw const FormatException();
      final index = p['index'];
      if (index is! int || index < 0 || index >= steps.length) {
        p['index'] = steps.indexWhere((s) => s['done'] != true);
        if (p['index'] == -1) p['index'] = steps.length - 1;
      }
      for (final step in steps) {
        if (step['minutes'] is! int ||
            [
              'phase',
              'title',
              'goal',
              'reading',
              'task',
              'check',
            ].any((k) => step[k] is! String)) {
          throw const FormatException();
        }
      }
    }
    for (final q in quizzes) {
      // Early versions stored one free-response question per chat.
      if (q['cid'] is String &&
          q['question'] is String &&
          q['answer'] is String &&
          !q.containsKey('items') &&
          !q.containsKey('picks') &&
          !q.containsKey('score') &&
          !q.containsKey('attempt')) {
        continue;
      }
      q.remove('inFlight');
      final items = List<Map<String, dynamic>>.from(q['items']);
      final picks = List<int>.from(q['picks']);
      if (items.length != 10 || picks.length != 10) {
        throw const FormatException();
      }
      for (final (i, item) in items.indexed) {
        final answer = item['answer'];
        if (item['question'] is! String ||
            item['explanation'] is! String ||
            List<String>.from(item['options']).length != 4 ||
            answer is! int ||
            answer < 0 ||
            answer > 3 ||
            picks[i] < (q['score'] == null ? -1 : 0) ||
            picks[i] > 3) {
          throw const FormatException();
        }
      }
    }
  }

  void load() {
    final f = file;
    if (f == null) return;
    try {
      if (!f.existsSync()) {
        final next = File('${f.path}.new'), prev = File('${f.path}.bak');
        if (next.existsSync() && !(Workspace(next)..load()).blocked) {
          next.renameSync(f.path);
        } else if (prev.existsSync()) {
          prev.copySync(f.path);
        } else if (next.existsSync()) {
          throw const FormatException();
        }
      }
      if (!f.existsSync()) return;
      final d = jsonDecode(f.readAsStringSync()) as Map;
      final prefs = d['preferences'] ?? {};
      if (['system', 'day', 'night'].contains(prefs['appearance'])) {
        appearance = prefs['appearance'];
      }
      if (prefs['palette'] is int) palette = prefs['palette'];
      showBasics = prefs['basics'] == true;
      reviewAnswers = prefs['reviewAnswers'] != false;
      detect = prefs['detect'] != false;
      enterSend = prefs['enter'] != false;
      webSearch = prefs['exa'] != false;
      zhihu = prefs['zhihu'] == true;
      fontScale = (prefs['scale'] as num? ?? 1).toDouble().clamp(.9, 1.2);
      grade = d['grade'];
      node = d['node'];
      plans.addAll(d['plans'] ?? {});
      for (final entry in (d['versions'] as Map? ?? {}).entries) {
        versions[entry.key] = List<Map<String, dynamic>>.from(entry.value);
      }
      mcpPath = d['mcpPath'] ?? '';
      mcpArgs = d['mcpArgs'] ?? '[]';
      checks.addAll(List<String>.from(d['checks'] ?? []));
      quizzes.addAll(List<Map<String, dynamic>>.from(d['quizzes'] ?? []));
      _validateRecords();
      final ids = List<int>.from(d['done']);
      if (ids.any((i) => i < 0 || i >= stages.length)) {
        throw const FormatException();
      }
      for (final i in stages.indexed.map((a) => a.$1)) {
        final row = d['items'][i];
        notes[i] = row['note'];
        drafts[i] = row['draft'];
        answers[i] = row['answer'];
        questions[i] = List<String>.from(row['questions']);
      }
      if (d['chats'] != null) {
        chats.addAll(List<Map<String, dynamic>>.from(d['chats']));
        for (final row in chats) {
          for (final msg in row['messages']) {
            if (msg['analysis'] != null) {
              msg['analysis'] = '知识识别失败，点击重试';
            }
            if (msg.remove('pending') == true) {
              msg['error'] = '上次生成中断';
            }
          }
        }
        active = d['active'];
      } else {
        for (int i = 0; i < stages.length; i++) {
          if (drafts[i]!.isNotEmpty || questions[i]!.isNotEmpty) {
            final row = newChat(i);
            row['title'] = '旧版提问 · ${stages[i].$1}';
            row['draft'] = drafts[i];
            row['messages'] = [
              for (final q in questions[i]!) {'role': 'user', 'content': q},
            ];
          }
        }
      }
      done
        ..clear()
        ..addAll(ids);
    } catch (_) {
      error = '本地记录读取失败。已暂停保存，请检查原文件。';
      _blocked = true;
    }
  }

  bool get blocked => _blocked;
  Workspace? recover({required bool backup}) {
    final f = file!;
    try {
      final source = backup ? File('${f.path}.bak') : f;
      if (!source.existsSync()) throw const FormatException();
      final copy = Workspace(source)..load();
      if (copy.blocked) throw const FormatException();
      if (backup) {
        if (f.existsSync()) {
          f.copySync(
            '${f.path}.damaged-${DateTime.now().microsecondsSinceEpoch}',
          );
        }
        source.copySync(f.path);
      }
      final restored = Workspace(f)..load();
      if (restored.blocked) throw const FormatException();
      return restored;
    } catch (_) {
      error = '未找到可用的记录或备份，请检查 ${f.path}';
      notifyListeners();
      return null;
    }
  }

  bool _blocked = false;
  Timer? _draft;
  void saveDraft() {
    _draft?.cancel();
    _draft = Timer(const Duration(milliseconds: 350), save);
  }

  @override
  void dispose() {
    if (_draft?.isActive == true) save();
    jobs.dispose();
    super.dispose();
  }

  void save() {
    _draft?.cancel();
    final f = file;
    if (f != null && !_blocked) {
      try {
        final text = jsonEncode({
          'preferences': {
            'appearance': appearance,
            'palette': palette,
            'basics': showBasics,
            'reviewAnswers': reviewAnswers,
            'detect': detect,
            'enter': enterSend,
            'exa': webSearch,
            'zhihu': zhihu,
            'scale': fontScale,
          },
          'grade': grade,
          'node': node,
          'plans': plans,
          'versions': versions,
          'checks': checks.toList(),
          'quizzes': quizzes,
          'mcpPath': mcpPath,
          'mcpArgs': mcpArgs,
          'chats': chats,
          'active': active,
          'done': done.toList(),
          'items': [
            for (int i = 0; i < stages.length; i++)
              {
                'note': notes[i] ?? '',
                'draft': drafts[i] ?? '',
                'questions': questions[i] ?? [],
                'answer': answers[i] ?? '',
              },
          ],
        });
        f.parent.createSync(recursive: true);
        final tmp = File('${f.path}.new')..writeAsStringSync(text, flush: true);
        if (f.existsSync()) f.renameSync('${f.path}.bak');
        tmp.renameSync(f.path);
        error = '';
      } catch (_) {
        error = '保存失败，修改仍保留在本次会话中。';
      }
    }
    notifyListeners();
  }

  void toggle(int i) {
    if (!done.remove(i)) done.add(i);
    save();
  }
}
