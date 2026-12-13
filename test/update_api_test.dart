import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/features/auth/services/activation_api.dart';

void main() {
  test('fetchUpdate reads an enabled update link', () async {
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(<String, Object?>{
        'ok': true,
        'enabled': true,
        'url': 'https://example.com/nara.apk',
        'message': 'new version',
        'version': '2.0.6',
      }));
      await request.response.close();
    });
    final ActivationApi api =
        ActivationApi(baseUrl: 'http://127.0.0.1:${server.port}');
    final AppUpdate update = await api.fetchUpdate();
    expect(update.enabled, isTrue);
    expect(update.url, 'https://example.com/nara.apk');
    expect(update.message, 'new version');
    expect(update.version, '2.0.6');
    await server.close(force: true);
  });

  test('fetchUpdate returns none when disabled', () async {
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(<String, Object?>{'ok': true, 'enabled': false}));
      await request.response.close();
    });
    final ActivationApi api =
        ActivationApi(baseUrl: 'http://127.0.0.1:${server.port}');
    final AppUpdate update = await api.fetchUpdate();
    expect(update.enabled, isFalse);
    await server.close(force: true);
  });

  test('fetchUpdate returns none when the server is unreachable', () async {
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final int port = server.port;
    await server.close(force: true);
    final ActivationApi api = ActivationApi(baseUrl: 'http://127.0.0.1:$port');
    final AppUpdate update = await api.fetchUpdate();
    expect(update.enabled, isFalse);
  });
}
