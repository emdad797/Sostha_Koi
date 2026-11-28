import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../net.dart';
import 'anthropic_service.dart';
import 'gemini_service.dart';
import 'openai_compatible_service.dart';

class AiException implements Exception {
  final String message;
  AiException(this.message);
  @override
  String toString() => message;
}

/// সব AI প্রোভাইডারের জন্য একই ইন্টারফেস।
abstract class AiService {
  String get providerName;

  Future<String> complete({
    required String system,
    required String user,
    Uint8List? image,
    String imageMime = 'image/jpeg',
    bool json = true,
    bool webSearch = false,
  });

  Future<List<String>> listModels();

  bool get supportsWebSearch => false;

  static String errorFrom(http.Response r) {
    try {
      final j = jsonDecode(Net.decode(r));
      if (j is Map) {
        final e = j['error'];
        if (e is Map && e['message'] != null) return '${r.statusCode}: ${e['message']}';
        if (e is String) return '${r.statusCode}: $e';
        if (j['message'] != null) return '${r.statusCode}: ${j['message']}';
      }
    } catch (_) {}
    final body = Net.decode(r);
    return '${r.statusCode}: ${body.length > 200 ? body.substring(0, 200) : body}';
  }
}

/// প্রোভাইডার প্রিসেট।
class AiProviders {
  static const none = 'none';
  static const gemini = 'gemini';
  static const openai = 'openai';
  static const openrouter = 'openrouter';
  static const groq = 'groq';
  static const deepseek = 'deepseek';
  static const anthropic = 'anthropic';
  static const custom = 'custom';

  static const all = [none, gemini, openai, anthropic, openrouter, groq, deepseek, custom];

  static const labels = {
    none: 'AI বন্ধ (None)',
    gemini: 'Google Gemini',
    openai: 'OpenAI (ChatGPT)',
    anthropic: 'Anthropic Claude',
    openrouter: 'OpenRouter',
    groq: 'Groq',
    deepseek: 'DeepSeek',
    custom: 'Custom (OpenAI-compatible)',
  };

  static const baseUrls = {
    openai: 'https://api.openai.com/v1',
    openrouter: 'https://openrouter.ai/api/v1',
    groq: 'https://api.groq.com/openai/v1',
    deepseek: 'https://api.deepseek.com/v1',
  };

  static const keyHelp = {
    gemini: 'aistudio.google.com → Get API key',
    openai: 'platform.openai.com → API keys',
    anthropic: 'console.anthropic.com → API Keys',
    openrouter: 'openrouter.ai → Keys',
    groq: 'console.groq.com → API Keys',
    deepseek: 'platform.deepseek.com → API keys',
    custom: 'আপনার প্রোভাইডারের OpenAI-compatible base URL ও key',
  };

  /// সেটিংস থেকে সার্ভিস তৈরি; key/model না থাকলে null।
  static AiService? create({
    required String provider,
    required String apiKey,
    required String model,
    String customBaseUrl = '',
    required Net net,
  }) {
    if (provider == none || apiKey.trim().isEmpty) return null;
    final m = model.trim();
    switch (provider) {
      case gemini:
        return GeminiService(apiKey: apiKey.trim(), model: m, net: net);
      case anthropic:
        return AnthropicService(apiKey: apiKey.trim(), model: m, net: net);
      case custom:
        if (customBaseUrl.trim().isEmpty) return null;
        return OpenAiCompatibleService(
            apiKey: apiKey.trim(), model: m, baseUrl: customBaseUrl.trim(), net: net, name: 'Custom');
      default:
        final base = baseUrls[provider];
        if (base == null) return null;
        return OpenAiCompatibleService(
            apiKey: apiKey.trim(), model: m, baseUrl: base, net: net, name: labels[provider] ?? provider);
    }
  }
}
