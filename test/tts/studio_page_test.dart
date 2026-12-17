import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/tts/pages/tts_page.dart';
import 'package:nara_tts/features/tts/models/history_entry.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/features/tts/widgets/action_dock.dart';
import 'package:nara_tts/shared/models/voice_metadata.dart';
import 'package:nara_tts/shared/models/voices.dart';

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
  bool disableAnimations = false,
  double viewInsetsBottom = 0,
}) {
  final AppSettings settings = AppSettings();
  return AppSettingsScope(
    settings: settings,
    child: MaterialApp(
      theme: buildNaraTheme(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
          viewInsets: viewInsetsBottom > 0
              ? EdgeInsets.only(bottom: viewInsetsBottom)
              : MediaQuery.of(context).viewInsets,
        ),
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('opening state shows the spinner and the engine label', (
    WidgetTester tester,
  ) async {
    final StudioController controller = _controller(ready: false)
      ..initialising = true;
    final L10n l = AppSettings().l10n;
    await tester.pumpWidget(
      _host(controller, QuotaService(identity: 't', license: 't')),
    );
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(find.text(l.openingEngine), findsOneWidget);
  });

  testWidgets('empty voice list shows the no-voice card', (
    WidgetTester tester,
  ) async {
    final StudioController controller = _controller(ready: false);
    final L10n l = AppSettings().l10n;
    await tester.pumpWidget(
      _host(controller, QuotaService(identity: 't', license: 't')),
    );
    expect(find.text(l.noVoiceTitle), findsOneWidget);
    expect(find.text(l.chooseVoice), findsOneWidget);
  });

  testWidgets('editor with text shows the character count', (
    WidgetTester tester,
  ) async {
    final StudioController controller = _controller(text: 'abc');
    final L10n l = AppSettings().l10n;
    await tester.pumpWidget(
      _host(controller, QuotaService(identity: 't', license: 't')),
    );
    expect(find.text(l.charCount(3)), findsOneWidget);
  });

  testWidgets('quota 0 disables the primary action and shows the reset hint', (
    WidgetTester tester,
  ) async {
    final StudioController controller = _controller(text: 'hello');
    final L10n l = AppSettings().l10n;
    await tester.pumpWidget(_host(controller, _ZeroQuota()));
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pump();
    expect(find.text(l.quotaResetTomorrow), findsOneWidget);
    final Finder primary = find.widgetWithText(FilledButton, l.play);
    expect(primary, findsOneWidget);
    expect(tester.widget<FilledButton>(primary).onPressed, isNull);
  });

  testWidgets('history renders one row per entry', (WidgetTester tester) async {
    final StudioController controller = _controller();
    controller.history.addAll(<HistoryEntry>[
      HistoryEntry(text: 'one', at: DateTime.now()),
      HistoryEntry(text: 'two', at: DateTime.now()),
      HistoryEntry(text: 'three', at: DateTime.now()),
    ]);
    await tester.pumpWidget(
      _host(controller, QuotaService(identity: 't', license: 't')),
    );
    await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
    await tester.pump();
    expect(find.byIcon(Icons.history_rounded), findsNWidgets(3));
  });

  testWidgets('tapping a sample loads its text', (WidgetTester tester) async {
    final StudioController controller = _controller();
    await tester.pumpWidget(
      _host(controller, QuotaService(identity: 't', license: 't')),
    );
    final String sample = samplePassages.first;
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pump();
    await tester.tap(find.text(sample).first);
    await tester.pump();
    expect(controller.text, sample);
  });

  testWidgets('action dock hides while the keyboard is open', (
    WidgetTester tester,
  ) async {
    final StudioController controller = _controller(text: 'hello');
    final L10n l = AppSettings().l10n;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      _host(controller, QuotaService(identity: 't', license: 't')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ActionDock), findsOneWidget);
    expect(find.text(l.play), findsNothing);
  });

  testWidgets('advanced speed slider changes the controller speed', (
    WidgetTester tester,
  ) async {
    final StudioController controller = _controller(text: 'hello');
    final L10n l = AppSettings().l10n;
    await tester.pumpWidget(
      _host(controller, QuotaService(identity: 't', license: 't')),
    );
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pump();
    await tester.tap(find.text(l.advanced));
    await tester.pumpAndSettle();
    final Finder slider = find.byType(Slider).first;
    await tester.drag(slider, const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(controller.speed, isNot(1.0));
  });

  for (final double width in <double>[360, 412]) {
    testWidgets('no overflow at ${width.toInt()}dp with text scale 1.3', (
      WidgetTester tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final StudioController controller = _controller(text: 'မင်္ဂလာပါ');
      await tester.pumpWidget(
        _host(
          controller,
          QuotaService(identity: 't', license: 't'),
          textScale: 1.3,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('reduced motion uses zero-duration animations', (
    WidgetTester tester,
  ) async {
    final StudioController controller = _controller(text: 'hello');
    await tester.pumpWidget(
      _host(
        controller,
        QuotaService(identity: 't', license: 't'),
        disableAnimations: true,
      ),
    );
    final Iterable<AnimatedSize> sizes = tester.widgetList<AnimatedSize>(
      find.byType(AnimatedSize),
    );
    expect(sizes, isNotEmpty);
    expect(
      sizes.every((AnimatedSize w) => w.duration == Duration.zero),
      isTrue,
    );
  });
}
