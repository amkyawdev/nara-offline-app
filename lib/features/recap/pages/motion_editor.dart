import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:nara_tts/features/recap/models/recap_catalog.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';

/// HTML-based motion editor (Alight Motion style) embedded in the recap page.
class MotionHtmlEditor extends StatefulWidget {
  const MotionHtmlEditor({super.key, required this.controller});

  final RecapController controller;

  @override
  State<MotionHtmlEditor> createState() => _MotionHtmlEditorState();
}

class _MotionHtmlEditorState extends State<MotionHtmlEditor> {
  late final WebViewController _web;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0F0B1A))
      ..addJavaScriptChannel(
        'MotionBridge',
        onMessageReceived: (JavaScriptMessage message) {
          try {
            final Object? decoded = jsonDecode(message.message);
            if (decoded is! Map) return;
            final Object? rawFrames = decoded['keyframes'];
            List<MotionKeyframe>? frames;
            if (rawFrames is List && rawFrames.length >= 2) {
              frames = rawFrames.whereType<Map>().map((Map frame) {
                return MotionKeyframe(
                  time: (frame['time'] as num?)?.toDouble() ?? 0,
                  scale: (frame['scale'] as num?)?.toDouble() ?? 1,
                  dx: (frame['dx'] as num?)?.toDouble() ?? 0,
                  dy: (frame['dy'] as num?)?.toDouble() ?? 0,
                  rotation: (frame['rotation'] as num?)?.toDouble() ?? 0,
                );
              }).toList(growable: false);
            }
            final Object? rawEffects = decoded['effects'];
            final List<String>? effects = rawEffects is List
                ? rawEffects.map((Object? item) => '$item').toList(growable: false)
                : null;
            widget.controller.applyMotionEffect(
              presetId: '${decoded['preset'] ?? 'none'}',
              intensity: (decoded['intensity'] as num?)?.toDouble() ?? 0.7,
              durationMs: (decoded['duration'] as num?)?.toInt() ?? 2000,
              animation: '${decoded['animation'] ?? ''}',
              keyframes: frames,
              effects: effects,
              effectIntensity:
                  (decoded['effectIntensity'] as num?)?.toDouble(),
              subtitleSize: (decoded['subtitleSize'] as num?)?.toDouble(),
            );
          } catch (_) {
            // Ignore malformed messages from the page.
          }
        },
      )
      ..loadFlutterAsset('assets/motion_editor.html');
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: WebViewWidget(controller: _web),
    );
  }
}
