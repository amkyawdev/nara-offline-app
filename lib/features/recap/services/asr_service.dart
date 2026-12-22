/// Calls the Nara worker's ASR endpoint.
///
/// The app never talks to Groq directly: the Cloudflare worker holds the Groq
/// key and runs cloud speech-to-text on the app's behalf.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nara_tts/features/auth/services/activation_api.dart';

class AsrSegment {
  const AsrSegment({
    required this.startMs,
    required this.endMs,
    required this.text,
    this.gender,
  });

  final int startMs;
  final int endMs;
  final String text;
  final String? gender;
}

class AsrService {
  AsrService({String? baseUrl})
      : _baseUrl = (baseUrl ?? ActivationApi.defaultBaseUrl)
            .replaceFirst(RegExp(r'/$'), '');

  final String _baseUrl;

  /// Upload a 16 kHz mono WAV and return timestamped segments.
  Future<List<AsrSegment>> transcribe({
    required String email,
    required String license,
    required String wavPath,
    String engine = 'auto',
    String mime = 'audio/wav',
    String geminiKey = '',
  }) async {
    final File file = File(wavPath);
    if (!await file.exists()) {
      throw StateError('အသံဖိုင် မတွေ့ပါ။');
    }
    final List<int> bytes = await file.readAsBytes();
    if (bytes.length > 15 * 1024 * 1024) {
      throw StateError(
        'Cloud ASR အတွက် အသံဖိုင် ကြီးလွန်းပါတယ် (၁၅ MB အထိ)။ '
        'ဗီဒီယို အတိုလုပ်ပါ သို့မဟုတ် On-device ASR ကို ရွေးပါ။',
      );
    }

    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request =
          await client.postUrl(Uri.parse('$_baseUrl/api/asr'));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(<String, Object?>{
        'email': email,
        'license': license,
        'audio': base64Encode(bytes),
        'mime': mime,
        'engine': engine,
        if (geminiKey.isNotEmpty) 'geminiKey': geminiKey,
      }));
      final HttpClientResponse response = await request.close();
      final String payload = await response.transform(utf8.decoder).join();
      final Object? decoded = payload.isEmpty ? null : jsonDecode(payload);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Object? raw = decoded is Map ? decoded['segments'] : null;
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((Map value) => AsrSegment(
                    startMs: (value['startMs'] as num?)?.toInt() ?? 0,
                    endMs: (value['endMs'] as num?)?.toInt() ?? 0,
                    text: '${value['text'] ?? ''}'.trim(),
                    gender: value['gender'] == null ? null : '${value['gender']}',
                  ))
              .where((AsrSegment segment) => segment.text.isNotEmpty)
              .toList(growable: false);
        }
        throw StateError('ASR တုံ့ပြန်မှု မမှန်ပါ။');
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
      throw StateError('ASR ဆာဗာ အချိန်ကျော်သွားပါသည်။');
    } finally {
      client.close(force: true);
    }
  }
}
