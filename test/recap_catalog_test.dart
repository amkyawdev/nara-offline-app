import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/recap/models/recap_catalog.dart';
import 'package:nara_tts/features/recap/pages/recap_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('recap catalog loads the Zero ONNX prompts and effects', () async {
    final List<RecapPrompt> prompts = await RecapCatalog.prompts();
    final List<RecapEffect> effects = await RecapCatalog.effects();

    expect(prompts.length, 10);
    expect(prompts.first.visualEffects, isNotEmpty);
    expect(effects.length, greaterThanOrEqualTo(10));
    expect(effects.where((RecapEffect e) => e.available), isNotEmpty);
  });

  test('every recap font asset is declared', () {
    expect(recapFonts.map((RecapFontOption f) => f.asset), contains(
      'assets/fonts/NotoSansMyanmar.ttf',
    ));
    expect(recapResolutions.length, 2);
  });

  testWidgets('recap page renders the new editor sections', (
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

    await tester.pumpWidget(
      AppSettingsScope(
        settings: settings,
        child: MaterialApp(
          theme: buildNaraTheme(),
          home: RecapPage(controller: recap, activation: activation),
        ),
      ),
    );
    for (var i = 0; i < 40 && recap.loading; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    expect(recap.loading, isFalse);

    expect(find.text('Live Box Player'), findsOneWidget);
    expect(find.text('Subtitles Stream'), findsOneWidget);
    expect(find.text('Upload template'), findsOneWidget);

    await tester.tap(find.text('Upload'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Movie'), findsOneWidget);
    expect(find.text('SRT'), findsOneWidget);
    expect(find.text('Audio'), findsWidgets);
    expect(find.text('Voice'), findsOneWidget);
    expect(find.text('Image'), findsOneWidget);
    recap.dispose();
    studio.dispose();
  });
}
