import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/app/version.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/recap/pages/recap_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/tts/pages/tts_page.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';

/// Studio workspace: one page with the five editing tools as tabs.
class StudioPage extends StatefulWidget {
  const StudioPage({
    super.key,
    required this.activation,
    required this.studio,
    required this.recap,
    required this.quota,
    required this.overlayEditor,
  });

  final ActivationController activation;
  final StudioController studio;
  final RecapController recap;
  final QuotaService quota;
  final ImageEditorController overlayEditor;

  @override
  State<StudioPage> createState() => _StudioPageState();
}

class _StudioPageState extends State<StudioPage> {
  static const List<(String, String)> _tools = <(String, String)>[
    ('Motion', 'motion'),
    ('Movie', 'movie'),
    ('TTS', 'tts'),
    ('Recap', 'recap'),
    ('Render', 'render'),
  ];

  int _index = 0;

  Widget _toolBody() {
    final ActivationController activation = widget.activation;
    final ImageEditorController overlay = widget.overlayEditor;
    return switch (_index) {
      0 => RecapPage(
          controller: widget.recap,
          activation: activation,
          overlayEditor: overlay,
          mode: RecapWorkspaceMode.motion,
          showBack: false,
          embedded: true,
        ),
      1 => RecapPage(
          controller: widget.recap,
          activation: activation,
          overlayEditor: overlay,
          mode: RecapWorkspaceMode.movie,
          showBack: false,
          embedded: true,
        ),
      2 => StudioScreen(
          controller: widget.studio,
          quota: widget.quota,
          activation: activation,
          embedded: true,
        ),
      3 => RecapPage(
          controller: widget.recap,
          activation: activation,
          overlayEditor: overlay,
          mode: RecapWorkspaceMode.recap,
          showBack: false,
          embedded: true,
        ),
      _ => RecapPage(
          controller: widget.recap,
          activation: activation,
          overlayEditor: overlay,
          mode: RecapWorkspaceMode.render,
          showBack: false,
          embedded: true,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                  child: Row(
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Image.asset(
                          'assets/branding/favicon.png',
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              l.appName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: p.ink,
                              ),
                            ),
                            Text(
                              'Studio',
                              style: TextStyle(
                                fontSize: 9.5,
                                color: p.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: p.goldSoft.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'v$kAppVersion',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: p.teal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    itemCount: _tools.length,
                    separatorBuilder: (BuildContext _, int _) =>
                        const SizedBox(width: 6),
                    itemBuilder: (BuildContext context, int index) {
                      final bool on = index == _index;
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => setState(() => _index = index),
                          borderRadius: BorderRadius.circular(10),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: on ? p.teal : p.card,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: on
                                    ? p.teal
                                    : p.ink.withValues(alpha: 0.08),
                              ),
                            ),
                            child: Row(
                              children: <Widget>[
                                NaraSvg(
                                  _tools[index].$2,
                                  size: 15,
                                  color: on ? p.onTeal : p.muted,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _tools[index].$1,
                                  style: TextStyle(
                                    fontFamily:
                                        l.isMyanmar ? kMyanmarFont : null,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: on ? p.onTeal : p.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 2),
                Expanded(child: _toolBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
