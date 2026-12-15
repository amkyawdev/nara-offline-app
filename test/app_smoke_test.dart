import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/app.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/features/about/about_page.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/docs/docs_page.dart';
import 'package:nara_tts/features/settings/settings_page.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';

void main() {
  testWidgets('onboarding renders, switches language and opens register',
      (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.myanmar.tts/app'),
      (MethodCall call) async {
        if (call.method == 'deviceId') return 'test-device';
        if (call.method == 'licenseGet') {
          return <String, Object?>{'license': null, 'email': null};
        }
        if (call.method == 'settingsGet') {
          return <String, Object?>{'language': 'my', 'lightMode': 'true'};
        }
        return null;
      },
    );
    final AppSettings settings = AppSettings();
    await tester.pumpWidget(NaraApp(settings: settings));
    await tester.pumpAndSettle();

    expect(find.text('အော့ဖ်လိုင်း · ကိုယ်ပိုင် · မြန်မာ'), findsOneWidget);

    await settings.setLanguage(AppLanguage.en);
    await tester.pumpAndSettle();
    expect(find.text('OFFLINE · PRIVATE · MYANMAR'), findsOneWidget);

    await settings.setLightMode(false);
    await tester.pumpAndSettle();
    final BuildContext context =
        tester.element(find.text('OFFLINE · PRIVATE · MYANMAR'));
    expect(Theme.of(context).brightness, Brightness.dark);

    await tester.scrollUntilVisible(find.text('Get started'), 300);
    await tester.ensureVisible(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Registration'), findsOneWidget);
    expect(find.text('1. Register with email'), findsOneWidget);
  });

  testWidgets('settings, docs and about pages render',
      (WidgetTester tester) async {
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
        if (call.method == 'storagePermissionStatus') return false;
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

    Widget wrap(Widget child) {
      return AppSettingsScope(
        settings: settings,
        child: MaterialApp(
          theme: buildNaraTheme(),
          darkTheme: buildNaraDarkTheme(),
          home: child,
        ),
      );
    }

    await tester.pumpWidget(
      wrap(SettingsPage(activation: activation, studio: studio, quota: quota)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Storage permission'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Storage permission'), findsOneWidget);

    await tester.pumpWidget(wrap(const DocsPage()));
    await tester.pumpAndSettle();
    expect(find.text('Docs'), findsOneWidget);
    expect(find.text('TTS pipeline'), findsOneWidget);

    await tester.pumpWidget(wrap(const AboutPage()));
    await tester.pumpAndSettle();
    expect(find.text('About'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Admin info'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Admin info'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('@amkyaw.dev.1'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('@amkyaw.dev.1'), findsOneWidget);
  });

  test('SRT parser keeps cue timing and dialogue', () {
    final StudioController controller = StudioController();
    controller.setText(
      '1\n'
      '00:00:01,000 --> 00:00:03,000\n'
      'မင်္ဂလာပါ\n\n'
      '2\n'
      '00:00:04,500 --> 00:00:06,000\n'
      'ကျေးဇူးတင်ပါတယ်\n',
    );
    expect(controller.srtCues.length, 2);
    expect(controller.srtCues.first.startMs, 1000);
    expect(controller.srtCues.first.endMs, 3000);
    expect(controller.srtCues.first.text, 'မင်္ဂလာပါ');
    expect(controller.srtCues.last.startMs, 4500);
    expect(controller.srtCues.last.text, 'ကျေးဇူးတင်ပါတယ်');
    controller.dispose();
  });
}
