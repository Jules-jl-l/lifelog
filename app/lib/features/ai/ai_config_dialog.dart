/// AI 服务配置弹窗：Base URL、API Key、对话模型与识图模型。
///
/// 适配任意「OpenAI 兼容」接口（DeepSeek / OpenAI / 硅基流动 / 通义千问 /
/// 本地 Ollama 等）。API Key 只写入本机安全存储，界面只显示掩码。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/settings_repository.dart';
import 'ai_providers.dart';

/// 掩码展示：只暴露前 5 位与后 4 位。
String maskApiKey(String key) => key.length <= 10
    ? '****'
    : '${key.substring(0, 5)}…${key.substring(key.length - 4)}';

Future<void> openAiConfigDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _AiConfigDialog(),
  );
}

/// 对话框自己持有输入控制器，避免退场动画期间 TextField 访问已释放的控制器。
class _AiConfigDialog extends ConsumerStatefulWidget {
  const _AiConfigDialog();

  @override
  ConsumerState<_AiConfigDialog> createState() => _AiConfigDialogState();
}

class _AiConfigDialogState extends ConsumerState<_AiConfigDialog> {
  final _baseUrl = TextEditingController();
  final _apiKey = TextEditingController();
  final _model = TextEditingController();
  final _visionModel = TextEditingController();
  var _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final config = await ref.read(aiServiceProvider).config();
    if (!mounted) return;
    _baseUrl.text = config.baseUrl;
    _apiKey.text = config.apiKey;
    _model.text = config.model;
    _visionModel.text = config.visionModel;
    setState(() => _loaded = true);
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    _visionModel.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final settings = ref.read(settingsRepositoryProvider);
    await settings.set(
      SettingKeys.aiBaseUrl,
      AiConfig.blankToDefault(_baseUrl.text, defaultAiBaseUrl),
    );
    await settings.set(
      SettingKeys.aiModel,
      AiConfig.blankToDefault(_model.text, defaultAiModel),
    );
    await settings.set(SettingKeys.aiVisionModel, _visionModel.text.trim());

    final key = _apiKey.text.trim();
    if (key.isEmpty) {
      await ref.read(securityStoreProvider).clearApiKey();
    } else {
      await ref.read(securityStoreProvider).saveApiKey(key);
    }

    ref.invalidate(aiConfigProvider);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _clearKey() async {
    await ref.read(securityStoreProvider).clearApiKey();
    ref.invalidate(aiConfigProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasKey = _apiKey.text.trim().isNotEmpty;

    return AlertDialog(
      title: const Text('AI 服务配置'),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '支持任意 OpenAI 兼容接口。API Key 只保存在本机安全存储，'
                '不会上传、也不会写进代码仓库。',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _baseUrl,
                enabled: _loaded,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Base URL',
                  hintText: 'https://api.deepseek.com',
                  helperText: 'OpenAI 需带版本路径，如 https://api.openai.com/v1',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _apiKey,
                enabled: _loaded,
                obscureText: true,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'API Key',
                  hintText: '必填',
                  helperText: '留空保存等于清除已存的 Key',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _model,
                enabled: _loaded,
                decoration: const InputDecoration(
                  labelText: '对话模型',
                  hintText: 'deepseek-chat',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _visionModel,
                enabled: _loaded,
                decoration: const InputDecoration(
                  labelText: '识图模型（可选）',
                  hintText: 'deepseek-flash',
                  helperText: '留空时 DeepSeek 用 deepseek-flash，其他服务复用对话模型',
                  helperMaxLines: 2,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (hasKey)
          TextButton(
            onPressed: _clearKey,
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            child: const Text('清除密钥'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _loaded ? _save : null,
          child: const Text('保存'),
        ),
      ],
    );
  }
}
