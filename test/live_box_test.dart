import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter/services.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/recap/pages/recap_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/features/recap/pages/live_preview.dart';
import 'package:nara_tts/features/recap/pages/preview_style.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

const PreviewTextStyle _style = PreviewTextStyle(
  title: '',
  titleX: -1,
  titleY: -1,
  titleScale: 1,
  watermark: '',
  watermarkX: -1,
  watermarkY: -1,
  watermarkScale: 1,
  subtitlePosition: 'bottom',
  subtitleAlign: 'center',
  subtitleX: -1,
  subtitleY: -1,
  subtitleSize: 0.05,
  subtitleScale: 1,
  subtitleMaxLines: 2,
  textColor: 0xFFFFFFFF,
  backgroundColor: 0xFF000000,
  backgroundOpacity: 0.4,
  fontFamily: 'NotoSansMyanmar',
  animation: 'fade',
);

Widget _host({
  required List<SrtCue> cues,
  required String fallbackText,
  String? headerTitle = 'Live Box Player',
  String layoutTarget = 'subtitle',
}) {
  return AppSettingsScope(
    settings: AppSettings(),
    child: MaterialApp(
      theme: buildNaraTheme(),
      home: Scaffold(
        body: RecapLivePreview(
          sourceWidth: 1920,
          sourceHeight: 1080,
          outputWidth: 0,
          outputHeight: 0,
          cues: cues,
          fallbackText: fallbackText,
          style: _style,
          layoutTarget: layoutTarget,
          onLayout: (String element, double? x, double? y, double? scale) {},
          onLayoutTarget: (String value) {},
          onEditSubtitles: () {},
          onOpenFull: () {},
          headerTitle: headerTitle,
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('live box renders with an empty controller at 360dp', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_host(cues: const <SrtCue>[], fallbackText: ''));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Live Box Player'), findsOneWidget);
    expect(find.byType(RecapLivePreview), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('live box shows the first cue and the layout targets', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const String line = 'မင်္ဂလာပါ ကမ္ဘာ';
    await tester.pumpWidget(
      _host(
        cues: const <SrtCue>[
          SrtCue(index: 0, startMs: 0, endMs: 1500, text: line),
          SrtCue(index: 1, startMs: 1600, endMs: 3000, text: 'ဒုတိယ စာကြောင်း'),
        ],
        fallbackText: line,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(line), findsWidgets);
    expect(find.byType(DropdownButton<String>), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('live box accepts an overlay layout target', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _host(cues: const <SrtCue>[], fallbackText: '', layoutTarget: 'logo'),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(L10n(AppLanguage.my).layoutLogo), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
