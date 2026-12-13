/// Calls the Nara worker's subtitle translation endpoint.
///
/// The Gemini engine is proxied by the Cloudflare worker as well: the key is
/// forwarded to the worker, never used against the Gemini API from the app.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:nara_tts/features/auth/services/activation_api.dart';

/// Which back ends a translation engine may use.
class TranslationRoute {
  const TranslationRoute({required this.offline, required this.cloud});

  /// The bundled English → Myanmar ONNX model.
  final bool offline;

  /// The Nara worker (ChatAnywhere / Gemini).
  final bool cloud;

  /// `auto` is the ChatAnywhere model behind the Cloudflare worker, `gemini`
  /// is Gemini only, and `offline` is the bundled NMT model only.
  static TranslationRoute of(String engine) => switch (engine) {
        'offline' => const TranslationRoute(offline: true, cloud: false),
        _ => const TranslationRoute(offline: false, cloud: true),
      };
}

class TranslationService {
  TranslationService({String? baseUrl})
      : _baseUrl = (baseUrl ?? ActivationApi.defaultBaseUrl)
            .replaceFirst(RegExp(r'/$'), '');

  final String _baseUrl;

  /// Returns one translated string per input, or throws with a user message.
  Future<List<String>> translate({
    required String email,
    required String license,
    required List<String> texts,
    String? model,
    String engine = 'auto',
    String geminiKey = '',
  }) async {
    final TranslationRoute route = TranslationRoute.of(engine);
    if (route.offline) {
      final List<String>? offline = await _translateOffline(texts);
      if (offline != null && offline.length == texts.length) return offline;
    }
    if (!route.cloud) {
      throw StateError('Offline NMT မော်ဒယ် မရှိသေးပါ။ Download နှိပ်ပါ။');
    }
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request =
          await client.postUrl(Uri.parse('$_baseUrl/api/translate'));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(<String, Object?>{
        'email': email,
        'license': license,
        'texts': texts,
        if (model != null && model.isNotEmpty) 'model': model,
        if (engine.isNotEmpty) 'engine': engine,
        if (geminiKey.isNotEmpty) 'geminiKey': geminiKey,
      }));
      final HttpClientResponse response = await request.close();
      final String payload = await response.transform(utf8.decoder).join();
      final Object? decoded = payload.isEmpty ? null : jsonDecode(payload);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Object? raw = decoded is Map ? decoded['translations'] : null;
        if (raw is List && raw.length == texts.length) {
          return raw.map((dynamic value) => '$value').toList(growable: false);
        }
        throw StateError('ဘာသာပြန် တုံ့ပြန်မှု မမှန်ပါ။');
      }
      if (decoded is Map) {
        throw StateError(
          '${decoded['message'] ?? decoded['error'] ?? 'HTTP ${response.statusCode}'}',
        );
      }
      throw StateError('HTTP ${response.statusCode}');
    } on SocketException {
      throw StateError('အင်တာနက် ချိတ်ဆက်မှု မရပါ။');
    } on TimeoutException {
      throw StateError('ဘာသာပြန် ဆာဗာ အချိန်ကျော်သွားပါသည်။');
    } finally {
      client.close(force: true);
    }
  }

  static const MethodChannel _engine = MethodChannel('com.myanmar.tts/engine');

  Future<List<String>?> _translateOffline(List<String> texts) async {
    // The offline model is English → Myanmar; skip other source languages.
    final int letters = texts.join().replaceAll(RegExp(r'[^A-Za-z]'), '').length;
    final int total = texts.join().replaceAll(RegExp(r'\s'), '').length;
    if (total == 0 || letters < total * 0.6) return null;
    try {
      final List<Object?>? raw =
          await _engine.invokeListMethod<Object?>('translateOffline', <String, Object?>{
        'texts': texts,
      });
      if (raw == null || raw.length != texts.length) return null;
      return raw.map((Object? value) => '$value').toList(growable: false);
    } catch (_) {
      return null;
    }
  }
}
