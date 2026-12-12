/// Calls the Nara worker's ChatAnywhere-backed subtitle translation endpoint.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nara_tts/features/auth/services/activation_api.dart';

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
}
