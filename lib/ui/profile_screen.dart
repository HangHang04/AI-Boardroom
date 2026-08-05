import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../game/models.dart';
import 'boardroom_theme.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('AI 配置池')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: controller.busy ? null : () => _edit(context),
          icon: const Icon(Icons.add),
          label: const Text('添加配置'),
        ),
        body: controller.profiles.isEmpty
            ? const _EmptyProfiles()
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 100),
                itemCount: controller.profiles.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final profile = controller.profiles[index];
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      leading: const CircleAvatar(
                        backgroundColor: BoardroomColors.wine,
                        foregroundColor: BoardroomColors.gold,
                        child: Icon(Icons.smart_toy_outlined),
                      ),
                      title: Text(
                        profile.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${profile.model}\n${profile.baseUrl}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      isThreeLine: true,
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) async {
                          if (value == 'edit') await _edit(context, profile);
                          if (value == 'delete') {
                            await controller.deleteProfile(profile);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('编辑')),
                          PopupMenuItem(value: 'delete', child: Text('删除')),
                        ],
                      ),
                      onTap: () => _edit(context, profile),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, [ApiProfile? existing]) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ProfileEditorScreen(controller: controller, existing: existing),
      ),
    );
  }
}

class _EmptyProfiles extends StatelessWidget {
  const _EmptyProfiles();
  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(34),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.key_off_outlined,
              size: 54,
              color: BoardroomColors.goldMuted,
            ),
            SizedBox(height: 18),
            Text(
              '还没有 AI 配置',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 8),
            Text(
              '添加 OpenAI 兼容接口后，就可以为 11 个 AI 座位分配模型。',
              textAlign: TextAlign.center,
              style: TextStyle(color: BoardroomColors.textMuted, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileEditorScreen extends StatefulWidget {
  const ProfileEditorScreen({
    super.key,
    required this.controller,
    this.existing,
  });
  final AppController controller;
  final ApiProfile? existing;

  @override
  State<ProfileEditorScreen> createState() => _ProfileEditorScreenState();
}

class _ProfileEditorScreenState extends State<ProfileEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _baseUrl;
  late final TextEditingController _model;
  final _key = TextEditingController();
  double _temperature = 0.8;
  int _timeout = 45;
  bool _allowHttp = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    final value = widget.existing;
    _name = TextEditingController(text: value?.name ?? '我的模型');
    _baseUrl = TextEditingController(
      text: value?.baseUrl ?? 'https://api.openai.com/v1',
    );
    _model = TextEditingController(text: value?.model ?? 'gpt-4.1-mini');
    _temperature = value?.temperature ?? 0.8;
    _timeout = value?.timeoutSeconds ?? 45;
    _allowHttp = value?.allowInsecureHttp ?? false;
  }

  ApiProfile get _profile => ApiProfile(
    id:
        widget.existing?.id ??
        'profile_${DateTime.now().microsecondsSinceEpoch}',
    name: _name.text.trim(),
    baseUrl: _baseUrl.text.trim(),
    model: _model.text.trim(),
    temperature: _temperature,
    timeoutSeconds: _timeout,
    allowInsecureHttp: _allowHttp,
  );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(widget.existing == null ? '添加 AI 配置' : '编辑 AI 配置'),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: '配置名称'),
                validator: _required,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _baseUrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Base URL',
                  hintText: 'https://example.com/v1',
                ),
                validator: _validateUrl,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _model,
                decoration: const InputDecoration(labelText: '模型名称'),
                validator: _required,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _key,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: widget.existing == null
                      ? 'API Key'
                      : 'API Key（留空则保持不变）',
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: widget.existing == null ? _required : null,
              ),
              const SizedBox(height: 24),
              Text(
                '温度 ${_temperature.toStringAsFixed(1)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Slider(
                value: _temperature,
                min: 0,
                max: 1.5,
                divisions: 15,
                onChanged: (value) => setState(() => _temperature = value),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: _timeout,
                decoration: const InputDecoration(labelText: '超时时间'),
                items: const [30, 45, 60, 90]
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text('$value 秒'),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _timeout = value ?? 45),
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.only(top: 10),
                value: _allowHttp,
                onChanged: (value) => setState(() => _allowHttp = value),
                title: const Text('允许不安全的 HTTP'),
                subtitle: const Text('仅用于可信局域网中的本地模型'),
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: widget.controller.busy ? null : _test,
                icon: const Icon(Icons.wifi_tethering),
                label: const Text('测试连接'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: widget.controller.busy ? null : _save,
                child: const Text('保存配置'),
              ),
              if (widget.controller.error != null) ...[
                const SizedBox(height: 14),
                Text(
                  widget.controller.error!,
                  style: const TextStyle(color: BoardroomColors.danger),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _test() async {
    if (!_formKey.currentState!.validate()) return;
    var key = _key.text.trim();
    if (key.isEmpty && widget.existing != null) {
      key = await widget.controller.repository.readApiKey(widget.existing!.id);
    }
    try {
      await widget.controller.testProfile(_profile, key);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('连接成功')));
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    try {
      await widget.controller.saveProfile(_profile, _key.text.trim());
      if (mounted) Navigator.pop(context);
    } catch (_) {}
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? '此项不能为空' : null;
  String? _validateUrl(String? value) {
    final required = _required(value);
    if (required != null) return required;
    final uri = Uri.tryParse(value!.trim());
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return '请输入完整 URL';
    if (uri.scheme != 'https' && !(_allowHttp && uri.scheme == 'http')) {
      return '默认只允许 HTTPS';
    }
    return null;
  }
}
