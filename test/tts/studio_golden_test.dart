import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/tts/models/history_entry.dart';
import 'package:nara_tts/features/tts/pages/tts_page.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/shared/models/voice_metadata.dart';
import 'package:nara_tts/shared/models/voices.dart';

/// CI (Flutter 3.50.2) and local 3.50.4 render a few pixels differently in the
/// history card; allow a 0.5% difference so a font hinting change cannot fail
/// the release build.
class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final ComparisonResult result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    return result.passed || result.diffPercent <= 0.005;
  }
}

class _ZeroQuota extends QuotaService {
  _ZeroQuota() : super(identity: 'test', license: 'test');

  @override
  int remaining(QuotaFeature feature) => 0;
}

NaraVoiceMetadata _metadata() => const NaraVoiceMetadata(
  voice: 'shoon',
  sampleRate: 24000,
  centers: <int>[],
  styles: <List<double>>[],
  vocab: <String, int>{},
);

StudioController _controller({bool ready = true, String text = ''}) {
  final StudioController controller = StudioController();
  controller.initialising = false;
  controller.text = text;
  if (ready) {
    controller.voice = naraVoices.first;
    controller.metadata = _metadata();
  }
  return controller;
}

Widget _host(
  StudioController controller,
  QuotaService quota, {
  double textScale = 1.0,
}) {
  final AppSettings settings = AppSettings();
  return AppSettingsScope(
    settings: settings,
    child: MaterialApp(
      theme: buildNaraTheme(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: StudioScreen(
        controller: controller,
        quota: quota,
        activation: ActivationController(),
        showBack: false,
      ),
    ),
  );
}

Future<void> _loadFonts() async {
  final FontLoader loader = FontLoader('NotoSansMyanmar');
  loader.addFont(rootBundle.load('assets/fonts/NotoSansMyanmar.ttf'));
  await loader.load();
}

void main() {
  setUpAll(() {
    final LocalFileComparator base =
        goldenFileComparator as LocalFileComparator;
    goldenFileComparator = _TolerantComparator(
      base.basedir.resolve('studio_golden_test.dart'),
    );
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    double width = 360,
    double textScale = 1.0,
    bool settle = true,
  }) async {
    await tester.binding.setSurfaceSize(Size(width, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pump();
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(
      find.byType(StudioScreen),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  testWidgets('opening', (WidgetTester tester) async {
    final StudioController controller = _controller(ready: false)
      ..initialising = true;
    await tester.pumpWidget(
      _host(controller, QuotaService(identity: 't', license: 't')),
    );
    await shoot(tester, 'studio_opening_360', settle: false);
  });

  testWidgets('empty voices', (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(
        _controller(ready: false),
        QuotaService(identity: 't', license: 't'),
      ),
    );
    await shoot(tester, 'studio_empty_360');
  });

  testWidgets('editing', (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(
        _controller(text: 'မင်္ဂလာပါ။ ဒါက စမ်းသပ်စာသား ဖြစ်ပါတယ်။'),
        QuotaService(identity: 't', license: 't'),
      ),
    );
    await shoot(tester, 'studio_editing_360');
  });

  testWidgets('editing at 412dp with text scale 1.3', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        _controller(text: 'မင်္ဂလာပါ။ ဒါက စမ်းသပ်စာသား ဖြစ်ပါတယ်။'),
        QuotaService(identity: 't', license: 't'),
        textScale: 1.3,
      ),
    );
    await shoot(tester, 'studio_editing_412_1.3', width: 412, textScale: 1.3);
  });

  testWidgets('generating', (WidgetTester tester) async {
    final StudioController controller = _controller(text: 'hello');
    controller.speaking = true;
    controller.chunkIndex = 1;
    controller.chunkTotal = 3;
    await tester.pumpWidget(
      _host(controller, QuotaService(identity: 't', license: 't')),
    );
    await shoot(tester, 'studio_generating_360', settle: false);
  });

  testWidgets('quota exhausted', (WidgetTester tester) async {
    await tester.pumpWidget(_host(_controller(text: 'hello'), _ZeroQuota()));
    await shoot(tester, 'studio_quota_zero_360');
  });

  testWidgets('history', (WidgetTester tester) async {
    final StudioController controller = _controller();
    controller.history.addAll(<HistoryEntry>[
      HistoryEntry(text: 'ယနေ့ စာသား', at: DateTime.now()),
      HistoryEntry(
        text: 'မနေ့က စာသား',
        at: DateTime.now().subtract(const Duration(days: 1)),
      ),
      HistoryEntry(text: 'အဟောင်း စာသား'),
    ]);
    await tester.pumpWidget(
      _host(controller, QuotaService(identity: 't', license: 't')),
    );
    await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
    await shoot(tester, 'studio_history_360');
  });
}
