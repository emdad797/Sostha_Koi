import 'dart:convert';
import 'dart:typed_data';

import '../net.dart';
import 'ai_service.dart';

/// Anthropic Claude (Messages API)।
class AnthropicService extends AiService {
  final String apiKey;
  final String model;
  final Net net;

  AnthropicService({required this.apiKey, required this.model, required this.net});

  @override
  String get providerName => 'Claude';

  Map<String, String> get _headers => {
        'x-api-key': apiKey,
        'anthropic-version': '2023-06-01',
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
    if (model.isEmpty) throw AiException('Settings-এ Claude মডেল বেছে নিন');
    final content = <Map<String, dynamic>>[
      if (image != null)
        {
          'type': 'image',
          'source': {'type': 'base64', 'media_type': imageMime, 'data': base64Encode(image)}
        },
      {'type': 'text', 'text': json ? '$user\n\nReturn ONLY valid JSON.' : user},
    ];
    final body = {
      'model': model,
      'max_tokens': 4096,
      'system': system,
      'messages': [
        {'role': 'user', 'content': content}
      ],
    };
    final r = await net.postJsonRaw('https://api.anthropic.com/v1/messages', body, headers: _headers);
    if (r.statusCode != 200) throw AiException('Claude ${AiService.errorFrom(r)}');
    final j = jsonDecode(Net.decode(r));
    final blocks = j['content'];
    if (blocks is! List) throw AiException('Claude খালি উত্তর দিয়েছে');
    return blocks
        .where((b) => b is Map && b['type'] == 'text')
        .map((b) => (b as Map)['text']?.toString() ?? '')
        .join('')
        .trim();
  }

  @override
  Future<List<String>> listModels() async {
    final r = await net.getRaw('https://api.anthropic.com/v1/models?limit=100', headers: _headers);
    if (r.statusCode != 200) throw AiException('Claude ${AiService.errorFrom(r)}');
    final j = jsonDecode(Net.decode(r));
    final data = j['data'] as List? ?? [];
    final ids = data.map((e) => e['id']?.toString()).whereType<String>().toList();
    ids.sort((a, b) {
      int rank(String n) => n.contains('haiku') ? 0 : (n.contains('sonnet') ? 1 : 2);
      return rank(a).compareTo(rank(b));
    });
    return ids;
  }
}
