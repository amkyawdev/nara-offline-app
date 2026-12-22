import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/recap/pages/recap_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/recap/widgets/editor_timeline.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

class _Harness {
  _Harness(this.studio, this.recap);

  final StudioController studio;
  final RecapController recap;
}

Future<_Harness> _pumpRecap(WidgetTester tester) async {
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
  await tester.pump(const Duration(milliseconds: 200));
  addTearDown(() {
    recap.dispose();
    studio.dispose();
  });
  return _Harness(studio, recap);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('recap editor shows the studio chrome and tool dock', (
    WidgetTester tester,
  ) async {
    final _Harness harness = await _pumpRecap(tester);

    expect(find.text('Save draft'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    expect(find.byType(RecapTimeline), findsOneWidget);
    expect(find.text('Live Box Player'), findsOneWidget);
    expect(find.text('Subtitles Stream'), findsOneWidget);
    expect(find.text('Clip 1 · Video'), findsOneWidget);
    expect(find.text('Movie'), findsOneWidget);
    expect(find.text('SRT'), findsOneWidget);
    expect(find.text('TTS'), findsNothing);
    expect(find.text('Recap'), findsNothing);

    await tester.tap(find.byTooltip('Text'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.text(const L10n(AppLanguage.en).textToolsTitle),
      findsOneWidget,
    );
    expect(find.text('Fonts'), findsOneWidget);

    await tester.tap(find.byTooltip('Frame'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Output frame for the whole video'), findsOneWidget);
    expect(find.text('ASR on / off'), findsOneWidget);
    expect(find.text('Speaker on / off'), findsOneWidget);
    expect(find.text('Scene auto'), findsOneWidget);

    expect(harness.recap.cues.length, 2);
  });

  testWidgets('undo restores the previous subtitle size', (
    WidgetTester tester,
  ) async {
    final _Harness harness = await _pumpRecap(tester);
    final double before = harness.recap.subtitleSize;

    harness.recap.setSubtitleSize(0.08);
    await tester.pump(const Duration(milliseconds: 500));
    expect(harness.recap.subtitleSize, closeTo(0.08, 1e-6));

    await tester.tap(find.byTooltip('Undo'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(harness.recap.subtitleSize, closeTo(before, 1e-6));

    await tester.tap(find.byTooltip('Redo'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(harness.recap.subtitleSize, closeTo(0.08, 1e-6));
  });
}
