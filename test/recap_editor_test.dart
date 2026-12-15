import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/recap/pages/recap_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/recap/widgets/editor_timeline.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('recap pro editor exposes timeline and five tools', (
    WidgetTester tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.myanmar.tts/engine_events'),
      (MethodCall call) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.myanmar.tts/app'),
      (MethodCall call) async {
        if (call.method == 'settingsGet') {
          return <String, Object?>{'language': 'en', 'lightMode': 'true'};
        }
        return null;
      },
    );
    await tester.binding.setSurfaceSize(const Size(1080, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final AppSettings settings = AppSettings();
    await settings.load();
    final StudioController studio = StudioController();
    final QuotaService quota = QuotaService(identity: 'test', license: 'test');
    final ActivationController activation = ActivationController();
    final RecapController recap = RecapController(
      studio: studio,
      quota: quota,
      activation: activation,
    );
    recap.cues = <SrtCue>[
      const SrtCue(index: 0, startMs: 0, endMs: 1200, text: 'မင်္ဂလာပါ'),
      const SrtCue(index: 1, startMs: 1400, endMs: 2600, text: 'စမ်းသပ်မှု'),
    ];
    recap.videoDurationMs = 3000;
    bool openedTts = false;

    await tester.pumpWidget(
      AppSettingsScope(
        settings: settings,
        child: MaterialApp(
          theme: buildNaraTheme(),
          home: RecapPage(
            controller: recap,
            activation: activation,
            onOpenTts: () => openedTts = true,
          ),
        ),
      ),
    );
    for (var i = 0; i < 40 && recap.loading; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Recap Studio'), findsOneWidget);
    expect(find.byType(RecapTimeline), findsOneWidget);
    expect(find.text('Timeline'), findsOneWidget);
    for (final String tool in <String>[
      'Motion',
      'Movie',
      'TTS',
      'Recap',
      'Render',
    ]) {
      expect(find.text(tool), findsOneWidget);
    }

    await tester.tap(find.text('Movie'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Movie size & resolution'), findsOneWidget);
    expect(find.text('Effects & Motion'), findsOneWidget);

    await tester.tap(find.text('TTS'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(openedTts, isTrue);

    recap.dispose();
    studio.dispose();
  });
}
