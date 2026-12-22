import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// Fixed action bar for the Studio page: one status line, the primary
/// play/generate action and the export shortcut.
class ActionDock extends StatelessWidget {
  const ActionDock({
    super.key,
    required this.controller,
    required this.onPlay,
    required this.onExport,
    this.quotaAllows = true,
    this.keyboardOpen = false,
  });

  final StudioController controller;
  final VoidCallback? onPlay;
  final VoidCallback? onExport;

  /// False when today's TTS quota is exhausted.
  final bool quotaAllows;

  /// True when the soft keyboard is open; the dock collapses.
  final bool keyboardOpen;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final bool keyboard = keyboardOpen;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final Duration slide = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 150);
    final bool speaking = controller.speaking || controller.preparing;
    final String status = controller.rendering
        ? l.rendering
        : speaking
        ? l.speaking
        : controller.error ?? l.statusReady;
    final String primary = controller.rendering
        ? l.rendering
        : speaking
        ? l.speaking
        : l.play;
    return AnimatedSize(
      duration: slide,
      curve: Curves.easeOut,
      child: keyboard
          ? const SizedBox(width: double.infinity)
          : SafeArea(
              top: false,
              child: Container(
                height: 64,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: p.card,
                  border: Border(
                    top: BorderSide(color: p.ink.withValues(alpha: 0.08)),
                  ),
                ),
                child: Column(
                  children: <Widget>[
                    if (controller.rendering)
                      // The controller exposes no render progress value.
                      const LinearProgressIndicator(minHeight: 3),
                    Expanded(
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              status,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                                fontSize: 13,
                                color: p.muted,
                              ),
                            ),
                          ),
                          if (speaking)
                            SizedBox(
                              width: 48,
                              height: 48,
                              child: IconButton(
                                onPressed: controller.stop,
                                tooltip: l.stop,
                                icon: const PixelIcon(Icons.stop_rounded, size: 22),
                              ),
                            ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 52,
                            child: FilledButton.icon(
                              onPressed: controller.canSpeak && quotaAllows
                                  ? onPlay
                                  : null,
                              style: FilledButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: PixelIcon(
                                speaking
                                    ? Icons.graphic_eq_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                              label: Text(
                                primary,
                                style: TextStyle(
                                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          SizedBox(
                            width: 48,
                            height: 48,
                            child: IconButton(
                              onPressed:
                                  controller.busy || controller.planned.isEmpty
                                  ? null
                                  : onExport,
                              tooltip: l.exportBoth,
                              icon: const PixelIcon(
                                Icons.download_rounded,
                                size: 22,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
