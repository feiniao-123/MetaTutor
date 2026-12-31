part of 'main.dart';

class AccessPage extends StatefulWidget {
  final ProviderConfig? current;
  final Future<void> Function(ProviderConfig) commit;
  final bool failed;
  const AccessPage(this.commit, {this.current, this.failed = false, super.key});
  @override
  State<AccessPage> createState() => _AccessState();
}

class _AccessState extends State<AccessPage> {
  late final url = TextEditingController(text: widget.current?.url);
  late final model = TextEditingController(text: widget.current?.model);
  final secret = TextEditingController();
  late bool responses = widget.current?.responses ?? false;
  bool show = false, busy = false;
  String message = '';
  @override
  void dispose() {
    url.dispose();
    model.dispose();
    secret.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final same = url.text.trim() == widget.current?.url;
    final key = secret.text.trim();
    final config = ProviderConfig(
      url.text.trim(),
      model.text.trim(),
      key.isEmpty && same ? widget.current!.key : key,
      responses: responses,
    );
    setState(() {
      busy = true;
      message = '';
    });
    try {
      config.endpoint;
      await widget.commit(config);
    } on FormatException catch (e) {
      message = e.message;
    } catch (_) {
      message = '无法在 Windows 中加密保存配置，请检查本机账户和目录权限。';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.current == null;
    return Scaffold(
      body: Row(
        children: [
          if (MediaQuery.sizeOf(context).width > 920)
            Expanded(
              flex: 5,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const CustomPaint(painter: Landscape()),
                  Positioned(
                    top: 64,
                    left: 46,
                    right: 24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.layers_rounded,
                              size: 32,
                              color: accent,
                            ),
                            const SizedBox(width: 10),
                            Text('MetaTutor', style: style(25, ink, bold)),
                          ],
                        ),
                        const SizedBox(height: 44),
                        Text('从一个问题出发', style: style(32, ink, bold)),
                        const SizedBox(height: 8),
                        Text('把每一次探索，留在自己的知识图谱里。', style: style(15)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            flex: 6,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 450),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!first)
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back),
                        ),
                      Text(
                        first ? '欢迎使用 MetaTutor' : '模型服务',
                        style: style(27, ink, bold),
                      ),
                      const SizedBox(height: 6),
                      sub(first ? '首次使用，请先连接你的模型服务。' : '更换服务地址后，请重新填写密钥。'),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          tag('✓  兼容 API'),
                          const Chip(label: Text('官方订阅 · 暂未开放')),
                        ],
                      ),
                      const SizedBox(height: 18),
                      DropdownButtonFormField<bool>(
                        initialValue: responses,
                        decoration: const InputDecoration(
                          labelText: '接口协议',
                          fillColor: Colors.white,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: false,
                            child: Text('Chat Completions'),
                          ),
                          DropdownMenuItem(
                            value: true,
                            child: Text('Responses'),
                          ),
                        ],
                        onChanged: (v) => setState(() => responses = v!),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: url,
                        decoration: const InputDecoration(
                          labelText: '服务地址 / Base URL',
                          hintText: 'https://example.com/v1',
                          fillColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: model,
                        decoration: const InputDecoration(
                          labelText: '模型名称',
                          hintText: '填写服务商提供的模型 ID',
                          fillColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: secret,
                        obscureText: !show,
                        enableSuggestions: false,
                        autocorrect: false,
                        onSubmitted: (_) {
                          if (!busy) submit();
                        },
                        decoration: InputDecoration(
                          labelText: 'API Key',
                          hintText: first ? '输入你的密钥' : '地址未变时留空沿用原密钥',
                          fillColor: Colors.white,
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => show = !show),
                            icon: Icon(
                              show
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      sub('配置由 Windows 加密保存在本机。保存时只检查格式，发送问题时才会调用所填服务。'),
                      if (widget.failed)
                        Text('旧配置无法读取，请重新填写。', style: style(13, Colors.red)),
                      if (message.isNotEmpty)
                        Text(message, style: style(13, Colors.red)),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton(
                          onPressed: busy ? null : submit,
                          child: Text(first ? '保存并进入' : '保存修改'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
