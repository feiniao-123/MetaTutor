part of 'main.dart';

class ZhihuSecret {
  static File get file =>
      File('${Platform.environment["LOCALAPPDATA"]}/MetaTutor/zhihu.dat');
  static Future<String> read() async {
    if (!file.existsSync()) return '';
    final bytes = await ProviderConfig.channel.invokeMethod<Uint8List>(
      'open',
      await file.readAsBytes(),
    );
    return utf8.decode(bytes!);
  }

  static Future<void> store(String secret) async {
    final bytes = await ProviderConfig.channel.invokeMethod<Uint8List>(
      'seal',
      utf8.encode(secret),
    );
    final temp = File('${file.path}.new');
    await temp.parent.create(recursive: true);
    await temp.writeAsBytes(bytes!, flush: true);
    await temp.rename(file.path);
  }
}

class Preferences extends StatefulWidget {
  final Workspace w;
  final Library lib;
  final ProviderConfig config;
  final Future<void> Function(ProviderConfig) commit;
  const Preferences(this.w, this.lib, this.config, this.commit, {super.key});
  @override
  State<Preferences> createState() => _PreferencesState();
}

class _PreferencesState extends State<Preferences> {
  Workspace get w => widget.w;
  int section = 0;
  final token = TextEditingController();
  final reports = <SearchService, String>{};
  final busy = <SearchService>{};
  @override
  void dispose() {
    token.dispose();
    super.dispose();
  }

  static const sections = [
    (Icons.tune, '通用'),
    (Icons.palette_outlined, '外观'),
    (Icons.auto_awesome_outlined, '模型服务'),
    (Icons.extension_outlined, '工具'),
    (Icons.lock_outline, '数据与隐私'),
  ];
  Future<void> test(SearchService service) async {
    final secret = token.text.trim();
    setState(() {
      busy.add(service);
      reports[service] = '正在连接…';
    });
    RemoteMcp? m;
    try {
      final key = service == SearchService.exa
          ? ''
          : secret.isNotEmpty
          ? secret
          : await ZhihuSecret.read();
      if (key.contains('\n') || key.contains('\r')) {
        throw const FormatException('请检查密钥格式');
      }
      m = RemoteMcp(service, token: key);
      final list = await m.discover();
      if (!mounted) return;
      if (service == SearchService.zhihu) {
        if (secret.isNotEmpty) await ZhihuSecret.store(secret);
        if (!mounted) return;
        token.clear();
        w.zhihu = true;
        w.save();
      }
      reports[service] = '已连接 · ${list.map((e) => e["name"]).join("、")}';
    } catch (e) {
      reports[service] = e is FormatException && e.source == null
          ? e.message
          : '连接失败，请检查网络或授权。';
    } finally {
      m?.close();
      if (mounted) setState(() => busy.remove(service));
    }
  }

  Widget setting(
    String label,
    String detail,
    bool value,
    ValueChanged<bool> fn,
  ) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    activeThumbColor: accent,
    title: Text(label, style: style(15, ink, bold)),
    subtitle: sub(detail),
    value: value,
    onChanged: (v) {
      fn(v);
      w.save();
    },
  );
  Widget card(String heading, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title(heading), const SizedBox(height: 12), ...children],
      ),
    ),
  );
  Widget search(SearchService service) {
    final zh = service == SearchService.zhihu;
    final has = zh && ZhihuSecret.file.existsSync();
    final loading = busy.contains(service);
    return card(zh ? '知乎 · 官方 MCP' : 'Exa · 网页搜索', [
      sub(
        zh
            ? '知乎站内搜索、热榜和全网检索。使用知乎开放平台的独立授权，按平台额度计费。'
            : '在答疑输入框选择网页搜索，可检索公开网页或读取指定网址。免密服务有频率限制。',
      ),
      const SizedBox(height: 10),
      SelectableText(service.url, style: style(12, muted)),
      if (zh) ...[
        const SizedBox(height: 12),
        TextField(
          controller: token,
          enabled: !loading,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: has ? '已加密保存 · 输入新密钥可替换' : 'Access Secret',
            hintText: '仅填密钥，不含 Bearer',
          ),
        ),
        TextButton.icon(
          onPressed: () => Clipboard.setData(
            const ClipboardData(
              text: 'https://developer.zhihu.com/docs?key=unified_mcp',
            ),
          ),
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('复制知乎接入指南链接'),
        ),
      ],
      if (!zh || has)
        setting('在答疑中可用', '选择来源后才会连接，执行搜索前核对参数。', zh ? w.zhihu : w.webSearch, (
          v,
        ) {
          if (zh) {
            w.zhihu = v;
          } else {
            w.webSearch = v;
          }
        }),
      Wrap(
        spacing: 8,
        children: [
          OutlinedButton(
            onPressed: loading ? null : () => test(service),
            child: Text(zh ? '测试并保存' : '测试连接'),
          ),
          if (has)
            TextButton(
              onPressed: loading
                  ? null
                  : () async {
                      if (await confirmText(
                            context,
                            '移除知乎授权？',
                            '本机保存的知乎密钥将删除。',
                            '移除',
                          ) &&
                          mounted) {
                        await ZhihuSecret.file.delete();
                        if (!mounted) return;
                        reports.remove(service);
                        token.clear();
                        w.zhihu = false;
                        w.save();
                      }
                    },
              child: const Text('移除密钥'),
            ),
        ],
      ),
      if (reports.containsKey(service)) sub(reports[service]!),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (section == 0 || section == 1)
          card('界面主题', [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (mode, label, icon) in [
                  ('system', '跟随系统', Icons.brightness_auto_outlined),
                  ('day', '白天模式', Icons.light_mode_outlined),
                  ('night', '黑夜模式', Icons.dark_mode_outlined),
                ])
                  ChoiceChip(
                    avatar: Icon(icon, size: 17),
                    label: Text(label),
                    selected: w.appearance == mode,
                    onSelected: (_) {
                      w.appearance = mode;
                      w.save();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            sub('主题色 · 用于按钮、选中项和进度条'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (i, p) in palettes.indexed)
                  ChoiceChip(
                    showCheckmark: false,
                    avatar: CircleAvatar(
                      backgroundColor: night ? p.$3 : p.$2,
                      child: activePalette == i
                          ? Icon(Icons.check, size: 14, color: surface)
                          : null,
                    ),
                    label: Text(p.$1),
                    selected: activePalette == i,
                    onSelected: (_) {
                      w.palette = i;
                      w.save();
                    },
                  ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  w.appearance = 'system';
                  w.palette = 0;
                  w.save();
                },
                child: const Text('恢复默认主题'),
              ),
            ),
          ]),
        if (section == 0) ...[
          card('学习偏好', [
            tag('${w.grade}  ·  ${widget.lib.spaces.length} 个空间'),
            const SizedBox(height: 12),
            sub(widget.lib.background),
            setting('显示早期基础知识', '在目录和图谱显示默认收起的基础节点。搜索始终覆盖全部知识。', w.showBasics, (
              v,
            ) {
              widget.lib.showBasics = w.showBasics = v;
            }),
            setting(
              '讲解复核',
              '有前置讲解或较长回答时，再让当前模型检查陌生术语和逻辑跳跃。会增加一次调用。',
              w.reviewAnswers,
              (v) => w.reviewAnswers = v,
            ),
            setting(
              '答后识别新知识',
              '额外调用模型，发送本轮问答与知识目录，确认后加入图谱。',
              w.detect,
              (v) => w.detect = v,
            ),
          ]),
          card('对话输入', [
            setting(
              'Enter 发送',
              '关闭后使用 Ctrl + Enter 发送。',
              w.enterSend,
              (v) => w.enterSend = v,
            ),
          ]),
        ],
        if (section == 1)
          card('文字大小', [
            Text('让讲解更适合阅读', style: style(21, ink, bold)),
            const Text('函数在某一点的导数，描述了它在这一点附近的变化速度。'),
            const SizedBox(height: 20),
            Row(
              children: [
                sub('小'),
                Expanded(
                  child: Slider(
                    value: w.fontScale,
                    min: .9,
                    max: 1.2,
                    divisions: 6,
                    onChanged: (v) {
                      w.fontScale = v;
                      w.save();
                    },
                  ),
                ),
                sub('${(w.fontScale * 100).round()}%'),
              ],
            ),
            TextButton(
              onPressed: () {
                w.fontScale = 1;
                w.save();
              },
              child: const Text('恢复默认字号'),
            ),
          ]),
        if (section == 2)
          card('当前服务', [
            tag(config.responses ? 'Responses' : 'Chat Completions'),
            const SizedBox(height: 16),
            Text(config.model, style: style(19, ink, bold)),
            SelectableText(config.url),
            const SizedBox(height: 14),
            FilledButton.icon(
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('更换 API 配置'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (ctx) => AccessPage((value) async {
                    await widget.commit(value);
                    if (ctx.mounted) Navigator.pop(ctx);
                  }, current: config),
                ),
              ),
            ),
          ]),
        if (section == 3) ...[
          search(SearchService.exa),
          search(SearchService.zhihu),
          panel(ToolSettings(w)),
        ],
        if (section == 4) ...[
          card('本地数据', [
            sub('对话、草稿和学习进度'),
            SelectableText(w.file?.path ?? '临时会话'),
            const Divider(height: 26),
            sub('知识图谱与笔记'),
            SelectableText(widget.lib.data['folder'] ?? '未连接'),
          ]),
          card('数据如何使用', [
            sub(
              '答疑会先将知识目录、学习状态和近期问答发给当前模型，编排必要的前置讲解。可在提问前预览或关闭本节点笔记摘录与近期练习的发送。答后识别可在通用设置关闭。规划仅使用本次填写的参数和教材资料。出题使用当前节点的笔记摘录、练习和近期问答，点击出题直接提交。',
            ),
            const SizedBox(height: 10),
            sub(
              '联网规划会向 Exa 发送指定教材或自由规划主题，再将资料摘要提供给模型。答疑中的外部搜索单独确认。密钥通过 Windows 当前用户加密保存。对话、笔记与学习记录在本机明文保存。',
            ),
          ]),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (ctx, c) {
        final wide = c.maxWidth > 750;
        final menu = Wrap(
          direction: wide ? Axis.vertical : Axis.horizontal,
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (i, s) in sections.indexed)
              SizedBox(
                width: wide ? 162 : null,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    backgroundColor: i == section ? mint : null,
                    foregroundColor: i == section ? accent : muted,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => setState(() => section = i),
                  icon: Icon(s.$1, size: 18),
                  label: Text(s.$2),
                ),
              ),
          ],
        );
        return wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  menu,
                  const SizedBox(width: 22),
                  Expanded(child: content),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [menu, const SizedBox(height: 14), content],
              );
      },
    );
  }
}
