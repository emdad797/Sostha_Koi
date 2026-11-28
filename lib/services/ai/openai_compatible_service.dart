import 'dart:convert';
import 'dart:typed_data';

import '../net.dart';
import 'ai_service.dart';

/// OpenAI / OpenRouter / Groq / DeepSeek / যেকোনো OpenAI-compatible API।
class OpenAiCompatibleService extends AiService {
  final String apiKey;
  final String model;
  final String baseUrl;
  final Net net;
  final String name;

  OpenAiCompatibleService({
    required this.apiKey,
    required this.model,
    required String baseUrl,
    required this.net,
    required this.name,
  }) : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), '');

  @override
  String get providerName => name;

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $apiKey',
        if (baseUrl.contains('openrouter.ai')) 'HTTP-Referer': 'https://github.com/sosta-koi',
        if (baseUrl.contains('openrouter.ai')) 'X-Title': 'Sosta Koi',
      };

  @override
  Future<String> complete({
    required String system,
    required String user,
    Uint8List? image,
    String imageMime = 'image/jpeg',
    bool json = true,
    bool webSearch = false,
  }) async {
    if (model.isEmpty) throw AiException('Settings-এ মডেল বেছে নিন');
    final userContent = image == null
        ? user
        : [
            {'type': 'text', 'text': user},
            {
              'type': 'image_url',
              'image_url': {'url': 'data:$imageMime;base64,${base64Encode(image)}'}
            },
          ];
    Map<String, dynamic> body(bool withFormat) => {
          'model': model,
          'messages': [
            {'role': 'system', 'content': system},
            {'role': 'user', 'content': userContent},
          ],
          if (withFormat && json) 'response_format': {'type': 'json_object'},
        };

    var r = await net.postJsonRaw('$baseUrl/chat/completions', body(true), headers: _headers);
    if (r.statusCode == 400 && json) {
      // কিছু মডেল response_format সাপোর্ট করে না — ছাড়া আবার চেষ্টা
      r = await net.postJsonRaw('$baseUrl/chat/completions', body(false), headers: _headers);
    }
    if (r.statusCode != 200) throw AiException('$name ${AiService.errorFrom(r)}');
    final j = jsonDecode(Net.decode(r));
    final choices = j['choices'];
    if (choices is! List || choices.isEmpty) throw AiException('$name খালি উত্তর দিয়েছে');
    final content = choices.first['message']?['content'];
    if (content is String) return content.trim();
    if (content is List) {
      return content.map((e) => e is Map ? (e['text'] ?? '') : '').join('').trim();
    }
    throw AiException('$name উত্তর বোঝা যায়নি');
  }

  @override
  Future<List<String>> listModels() async {
    final r = await net.getRaw('$baseUrl/models', headers: _headers);
    if (r.statusCode != 200) throw AiException('$name ${AiService.errorFrom(r)}');
    final j = jsonDecode(Net.decode(r));
    final data = (j is Map ? j['data'] : j) as List? ?? [];
    final ids = data
        .map((e) => e is Map ? e['id']?.toString() : e?.toString())
        .whereType<String>()
        .where((id) =>
            !id.contains('embedding') &&
            !id.contains('whisper') &&
            !id.contains('tts') &&
            !id.contains('dall-e') &&
            !id.contains('moderation'))
        .toList();
    ids.sort();
    return ids;
  }
}
