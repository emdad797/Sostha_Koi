import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class NetException implements Exception {
  final String message;
  final int? statusCode;
  NetException(this.message, {this.statusCode});
  @override
  String toString() => message;
}

/// সব নেটওয়ার্ক কল এখান দিয়ে যায়: টাইমআউট, রিট্রাই, UTF-8 ডিকোড।
class Net {
  static const userAgent =
      'Mozilla/5.0 (Linux; Android 14; SM-A556E) AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/131.0.0.0 Mobile Safari/537.36';

  final http.Client _client;
  Duration timeout;

  Net({Duration? timeout, http.Client? client})
      : timeout = timeout ?? const Duration(seconds: 12),
        _client = client ?? http.Client();

  Map<String, String> _headers(Map<String, String>? extra, {bool json = false}) => {
        'User-Agent': userAgent,
        'Accept': json
            ? 'application/json, text/plain, */*'
            : 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Accept-Language': 'en-US,en;q=0.9,bn;q=0.8',
        ...?extra,
      };

  Future<http.Response> _send(Future<http.Response> Function() fn, Duration t) async {
    int attempt = 0;
    while (true) {
      attempt++;
      try {
        final r = await fn().timeout(t);
        if (r.statusCode >= 500 && attempt < 2) continue;
        return r;
      } on TimeoutException {
        throw NetException('সময় শেষ (timeout)');
      } on SocketException {
        if (attempt < 2) continue;
        throw NetException('ইন্টারনেট/সার্ভারে সংযোগ হয়নি');
      } on http.ClientException catch (e) {
        if (attempt < 2) continue;
        throw NetException('সংযোগ সমস্যা: ${e.message}');
      } on HandshakeException {
        throw NetException('নিরাপদ সংযোগ (SSL) ব্যর্থ');
      }
    }
  }

  static String decode(http.Response r) => utf8.decode(r.bodyBytes, allowMalformed: true);

  void _check(http.Response r) {
    if (r.statusCode == 403 || r.statusCode == 429) {
      throw NetException('সাইট অনুরোধ আটকে দিয়েছে (${r.statusCode})', statusCode: r.statusCode);
    }
    if (r.statusCode >= 400) {
      throw NetException('সার্ভার ত্রুটি (${r.statusCode})', statusCode: r.statusCode);
    }
  }

  Future<String> getText(String url, {Map<String, String>? headers, Duration? timeout}) async {
    final uri = Uri.parse(url);
    final r = await _send(() => _client.get(uri, headers: _headers(headers)), timeout ?? this.timeout);
    _check(r);
    return decode(r);
  }

  Future<dynamic> getJson(String url, {Map<String, String>? headers, Duration? timeout}) async {
    final uri = Uri.parse(url);
    final r = await _send(
        () => _client.get(uri, headers: _headers(headers, json: true)), timeout ?? this.timeout);
    _check(r);
    final body = decode(r).trim();
    try {
      return jsonDecode(body);
    } catch (_) {
      throw NetException('JSON পাওয়া যায়নি (সাইট হয়তো ব্লক করেছে)');
    }
  }

  /// API কল (AI/Serper)। ত্রুটির বডি সহ রিটার্ন করে যাতে আসল মেসেজ দেখানো যায়।
  Future<http.Response> postJsonRaw(String url, Object body,
      {Map<String, String>? headers, Duration? timeout}) {
    final uri = Uri.parse(url);
    return _send(
      () => _client.post(uri,
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            ...?headers,
          },
          body: jsonEncode(body)),
      timeout ?? const Duration(seconds: 60),
    );
  }

  Future<http.Response> getRaw(String url, {Map<String, String>? headers, Duration? timeout}) {
    final uri = Uri.parse(url);
    return _send(() => _client.get(uri, headers: headers), timeout ?? const Duration(seconds: 30));
  }
}
