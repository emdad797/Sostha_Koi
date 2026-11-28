import 'dart:convert';
import 'dart:typed_data';

import '../net.dart';
import 'ai_service.dart';

/// Google Gemini (generateContent API)।
class GeminiService extends AiService {
  final String apiKey;
  final String model;
  final Net net;

  static const _base = 'https://generativelanguage.googleapis.com/v1beta';

  GeminiService({required this.apiKey, required this.model, required this.net});

  @override
  String get providerName => 'Gemini';

  @override
  bool get supportsWebSearch => true;

  @override
  Future<String> complete({
    required String system,
    required String user,
    Uint8List? image,
    String imageMime = 'image/jpeg',
    bool json = true,
    bool webSearch = false,
  }) async {
    if (model.isEmpty) throw AiException('Settings-এ Gemini মডেল বেছে নিন');
    final parts = <Map<String, dynamic>>[
      {'text': user},
      if (image != null)
        {
          'inline_data': {'mime_type': imageMime, 'data': base64Encode(image)}
        },
    ];
    final body = <String, dynamic>{
      'systemInstruction': {
        'parts': [
          {'text': system}
        ]
      },
      'contents': [
        {'role': 'user', 'parts': parts}
      ],
      'generationConfig': {
        'temperature': 0.2,
        // গুগল সার্চ টুলের সাথে JSON মোড সব মডেলে চলে না, তাই তখন বাদ।
        if (json && !webSearch) 'responseMimeType': 'application/json',
      },
      if (webSearch)
        'tools': [
          {'google_search': <String, dynamic>{}}
        ],
    };
    final r = await net.postJsonRaw('$_base/models/$model:generateContent', body,
        headers: {'x-goog-api-key': apiKey});
    if (r.statusCode != 200) throw AiException('Gemini ${AiService.errorFrom(r)}');
    final j = jsonDecode(Net.decode(r));
    final cands = j['candidates'];
    if (cands is! List || cands.isEmpty) {
      final block = j['promptFeedback']?['blockReason'];
      throw AiException('Gemini কোনো উত্তর দেয়নি${block != null ? ' ($block)' : ''}');
    }
    final p = cands.first['content']?['parts'];
    if (p is! List) throw AiException('Gemini খালি উত্তর দিয়েছে');
    return p.map((e) => (e is Map ? e['text'] : null) ?? '').join('').trim();
  }

  @override
  Future<List<String>> listModels() async {
    final r = await net.getRaw('$_base/models?pageSize=200', headers: {'x-goog-api-key': apiKey});
    if (r.statusCode != 200) throw AiException('Gemini ${AiService.errorFrom(r)}');
    final j = jsonDecode(Net.decode(r));
    final out = <String>[];
    for (final m in (j['models'] as List? ?? [])) {
      final methods = (m['supportedGenerationMethods'] as List?)?.map((e) => e.toString()) ?? [];
      if (!methods.contains('generateContent')) continue;
      final name = m['name'].toString().replaceFirst('models/', '');
      if (name.contains('embedding') || name.contains('tts') || name.contains('image-generation')) continue;
      out.add(name);
    }
    out.sort((a, b) => _rank(a).compareTo(_rank(b)));
    return out;
  }

  int _rank(String n) {
    if (n.contains('flash') && !n.contains('lite')) return 0;
    if (n.contains('flash')) return 1;
    if (n.contains('pro')) return 2;
    return 3;
  }
}
