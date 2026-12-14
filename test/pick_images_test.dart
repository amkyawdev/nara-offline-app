import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/core/platform/platform_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('com.myanmar.tts/app');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('parses the native image list', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      if (call.method == 'pickImages') {
        return <String, Object?>{
          'status': 'ok',
          'images': <Map<String, Object?>>[
            <String, Object?>{
              'name': 'logo.png',
              'path': '/data/app/logo.png',
              'size': 1234,
            },
          ],
        };
      }
      return null;
    });

    final PickImagesResult result = await const PlatformBridge().pickImages();
    expect(result.status, 'ok');
    expect(result.images.length, 1);
    expect(result.images.single.path, '/data/app/logo.png');
  });

  test('reports a canceled pick', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      if (call.method == 'pickImages') {
        return <String, Object?>{
          'status': 'canceled',
          'images': <Map<String, Object?>>[],
        };
      }
      return null;
    });

    final PickImagesResult result = await const PlatformBridge().pickImages();
    expect(result.status, 'canceled');
    expect(result.images, isEmpty);
  });
}
