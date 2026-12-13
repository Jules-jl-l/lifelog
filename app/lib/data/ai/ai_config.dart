/// AI 服务配置：Base URL、API Key、对话模型与识图模型。
///
/// 任何「OpenAI 兼容」接口都能用：DeepSeek、OpenAI、硅基流动、通义千问、
/// 本地 Ollama / vLLM 等，只要填对 Base URL 与模型名。
library;

import '../settings_repository.dart';

/// 未配置时使用的默认服务（DeepSeek）。
const defaultAiBaseUrl = 'https://api.deepseek.com';
const defaultAiModel = 'deepseek-chat';
const defaultAiVisionModel = 'deepseek-flash';

/// 把用户填写的 Base URL 归一化成 chat/completions 地址。
///
/// - `https://api.deepseek.com` → `https://api.deepseek.com/chat/completions`
/// - `https://api.openai.com/v1` → `https://api.openai.com/v1/chat/completions`
/// - 已经以 `/chat/completions` 结尾时原样返回
String chatCompletionsEndpoint(String baseUrl) {
  final trimmed = baseUrl.trim();
  if (trimmed.isEmpty) return '$defaultAiBaseUrl/chat/completions';
  final withoutSlash = trimmed.endsWith('/')
      ? trimmed.substring(0, trimmed.length - 1)
      : trimmed;
  if (withoutSlash.endsWith('/chat/completions')) return withoutSlash;
  return '$withoutSlash/chat/completions';
}

class AiConfig {
  const AiConfig({
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    this.visionModel = '',
  });

  final String baseUrl;
  final String apiKey;

  /// 文本对话使用的模型名。
  final String model;

  /// 识图使用的模型名；留空时按 [resolvedVisionModel] 推断。
  final String visionModel;

  bool get hasKey => apiKey.trim().isNotEmpty;

  String get chatEndpoint => chatCompletionsEndpoint(baseUrl);

  /// 识图模型：显式配置优先；未配置时 DeepSeek 用 `deepseek-flash`，
  /// 其他兼容服务认为多模态与对话共用一个模型，直接复用 [model]。
  String get resolvedVisionModel {
    final explicit = visionModel.trim();
    if (explicit.isNotEmpty) return explicit;
    return _isDefaultBaseUrl ? defaultAiVisionModel : model;
  }

  /// 供界面展示的服务标识，例如 `api.openai.com`。
  String get host {
    final uri = Uri.tryParse(chatEndpoint);
    return uri?.host.isNotEmpty == true ? uri!.host : baseUrl;
  }

  bool get _isDefaultBaseUrl {
    final normalized = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return normalized.isEmpty || normalized == defaultAiBaseUrl;
  }

  AiConfig copyWith({
    String? baseUrl,
    String? apiKey,
    String? model,
    String? visionModel,
  }) => AiConfig(
    baseUrl: baseUrl ?? this.baseUrl,
    apiKey: apiKey ?? this.apiKey,
    model: model ?? this.model,
    visionModel: visionModel ?? this.visionModel,
  );

  static String blankToDefault(String? value, String fallback) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? fallback : trimmed;
  }

  /// 从设置项还原配置。[apiKey] 来自安全存储，其余来自 `app_settings`。
  factory AiConfig.fromSettings({
    required Map<String, String?> values,
    required String? apiKey,
  }) => AiConfig(
    baseUrl: blankToDefault(values[SettingKeys.aiBaseUrl], defaultAiBaseUrl),
    apiKey: (apiKey ?? '').trim(),
    model: blankToDefault(values[SettingKeys.aiModel], defaultAiModel),
    visionModel: values[SettingKeys.aiVisionModel]?.trim() ?? '',
  );
}
