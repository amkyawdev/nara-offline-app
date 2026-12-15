import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/recap/widgets/motion_library_panel.dart';
import 'package:nara_tts/features/studio/studio_home_page.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';

void main() {
  testWidgets('studio home lists the five editing tools', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.myanmar.tts/app'),
      (MethodCall call) async {
        if (call.method == 'deviceId') return 'test-device';
        if (call.method == 'licenseGet') {
          return <String, Object?>{
            'license': 'test-license',
            'email': 'test@example.com',
            'approved': true,
          };
        }
        if (call.method == 'settingsGet') {
          return <String, Object?>{'language': 'en', 'lightMode': 'true'};
        }
        return null;
      },
    );

    final AppSettings settings = AppSettings();
    await settings.load();
    final ActivationController activation = ActivationController();
    await activation.restore();
    final StudioController studio = StudioController();
    final QuotaService quota = QuotaService(
      identity: activation.email,
      license: activation.license,
    );
    await quota.load();
    final RecapController recap = RecapController(
      studio: studio,
      quota: quota,
      activation: activation,
    );
    final ImageEditorController editor = ImageEditorController();

    await tester.pumpWidget(
      AppSettingsScope(
        settings: settings,
        child: MaterialApp(
          theme: buildNaraTheme(),
          darkTheme: buildNaraDarkTheme(),
          home: StudioHomePage(
            activation: activation,
            studio: studio,
            recap: recap,
            quota: quota,
            overlayEditor: editor,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Editing tools'), findsOneWidget);
    expect(find.text('Motion Editor'), findsOneWidget);
    expect(find.text('Movie Editing'), findsOneWidget);
    expect(find.text('TTS Editor'), findsOneWidget);
    expect(find.text('Recap Editor'), findsOneWidget);
    expect(find.text('Render'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
    expect(find.byType(NaraSvgCard), findsNWidgets(7));
  });

  test('motion library exposes four SVG categories', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final MotionLibrary library = await MotionLibrary.load();
    expect(library.categories.length, 4);
    expect(library.categories.first.groups, isNotEmpty);
    expect(
      library.categories.map((MotionLibraryCategory c) => c.id),
      containsAll(<String>['text', 'cinema', 'camera', 'particles']),
    );
  });
}
