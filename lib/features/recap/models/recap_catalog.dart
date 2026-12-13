/// Zero ONNX recap catalog: prompt templates, effects and output styles.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart' show IconData, Icons;

class RecapPrompt {
  const RecapPrompt({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.tone,
    required this.subtitleStyle,
    required this.narrationStyle,
    required this.prompt,
    required this.duration,
    required this.exampleInput,
    required this.exampleOutput,
    required this.visualEffects,
    this.demoVideo,
  });

  final String id;
  final String name;
  final String category;
  final String description;
  final String tone;
  final String subtitleStyle;
  final String narrationStyle;
  final String prompt;
  final String duration;
  final String exampleInput;
  final String exampleOutput;
  final List<String> visualEffects;
  final String? demoVideo;

  factory RecapPrompt.fromJson(Map<String, dynamic> json) => RecapPrompt(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        category: '${json['category'] ?? ''}',
        description: '${json['description'] ?? ''}',
        tone: '${json['tone'] ?? ''}',
        subtitleStyle: '${json['subtitle_style'] ?? ''}',
        narrationStyle: '${json['narration_style'] ?? ''}',
        prompt: '${json['prompt'] ?? ''}',
        duration: '${json['duration'] ?? ''}',
        exampleInput: '${json['example_input'] ?? ''}',
        exampleOutput: '${json['example_output'] ?? ''}',
        visualEffects:
            (json['visual_effects'] as List<dynamic>? ?? const <dynamic>[])
                .map((dynamic e) => '$e')
                .toList(growable: false),
        demoVideo: (json['demo_video'] is String &&
                (json['demo_video'] as String).trim().isNotEmpty)
            ? json['demo_video'] as String
            : null,
      );
}

class RecapEffect {
  const RecapEffect({
    required this.id,
    required this.name,
    required this.category,
    required this.type,
    required this.description,
    required this.available,
    required this.version,
  });

  final String id;
  final String name;
  final String category;
  final String type;
  final String description;
  final bool available;
  final String version;

  factory RecapEffect.fromJson(Map<String, dynamic> json) => RecapEffect(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        category: '${json['category'] ?? ''}',
        type: '${json['type'] ?? ''}',
        description: '${json['description'] ?? ''}',
        available: json['available'] != false,
        version: '${json['version'] ?? '1.0.0'}',
      );
}

class RecapCatalog {
  static Future<List<RecapPrompt>> prompts() async {
    final String raw =
        await rootBundle.loadString('assets/data/recap_prompts.json');
    final Map<String, dynamic> json = jsonDecode(raw) as Map<String, dynamic>;
    return (json['prompts'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(RecapPrompt.fromJson)
        .toList(growable: false);
  }

  static Future<List<RecapEffect>> effects() async {
    final String raw =
        await rootBundle.loadString('assets/data/recap_effects.json');
    final Map<String, dynamic> json = jsonDecode(raw) as Map<String, dynamic>;
    return (json['effects'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(RecapEffect.fromJson)
        .toList(growable: false);
  }
}

class RecapFontOption {
  const RecapFontOption({
    required this.id,
    required this.label,
    required this.asset,
    required this.family,
  });

  final String id;
  final String label;
  final String asset;
  final String family;
}

const List<RecapFontOption> recapFonts = <RecapFontOption>[
  RecapFontOption(
    id: 'sans',
    label: 'Noto Sans Myanmar',
    asset: 'assets/fonts/NotoSansMyanmar.ttf',
    family: 'NotoSansMyanmar',
  ),
  RecapFontOption(
    id: 'serif',
    label: 'Noto Serif Myanmar',
    asset: 'assets/fonts/NotoSerifMyanmar-Regular.ttf',
    family: 'NotoSerifMyanmar',
  ),
  RecapFontOption(
    id: 'padauk',
    label: 'Padauk',
    asset: 'assets/fonts/Padauk-Regular.ttf',
    family: 'Padauk',
  ),
  RecapFontOption(
    id: 'akkhyar',
    label: 'Akkhayar',
    asset: 'assets/fonts/Akkhayar-Space-Regular.ttf',
    family: 'Akkhayar',
  ),
  RecapFontOption(
    id: 'pyidaungsu',
    label: 'Pyidaungsu',
    asset: 'assets/fonts/Pyidaungsu-Regular.ttf',
    family: 'Pyidaungsu',
  ),
  RecapFontOption(
    id: 'myanmar3',
    label: 'Myanmar3',
    asset: 'assets/fonts/Myanmar3.ttf',
    family: 'Myanmar3',
  ),
  RecapFontOption(
    id: 'masterpiece',
    label: 'Masterpiece Uni Round',
    asset: 'assets/fonts/MasterpieceUniRound.ttf',
    family: 'MasterpieceUniRound',
  ),
  RecapFontOption(
    id: 'cherry',
    label: 'Cherry Unicode',
    asset: 'assets/fonts/CherryUnicode.ttf',
    family: 'CherryUnicode',
  ),
  RecapFontOption(
    id: 'jasmine',
    label: 'Jasmine Unicode',
    asset: 'assets/fonts/JasmineUnicode.ttf',
    family: 'JasmineUnicode',
  ),
  RecapFontOption(
    id: 'gantgaw',
    label: 'Gantgaw',
    asset: 'assets/fonts/Gantgaw-Regular.ttf',
    family: 'Gantgaw',
  ),
  RecapFontOption(
    id: 'angoun',
    label: 'Myanmar Angoun',
    asset: 'assets/fonts/MyanmarAngoun.ttf',
    family: 'MyanmarAngoun',
  ),
  RecapFontOption(
    id: 'kt',
    label: 'KT Unicode',
    asset: 'assets/fonts/KTUnicode.ttf',
    family: 'KTUnicode',
  ),
  RecapFontOption(
    id: 'mon3',
    label: 'MON3 Anonta',
    asset: 'assets/fonts/MON3Anonta.ttf',
    family: 'MON3Anonta',
  ),
];

class RecapResolution {
  const RecapResolution({
    required this.id,
    required this.label,
    required this.width,
    required this.height,
  });

  final String id;
  final String label;
  final int width;
  final int height;

  /// Keep the source aspect ratio: the short side comes from the selected
  /// preset (720 or 1080) and the long side follows the clip. This keeps the
  /// live editor's normalised positions identical in the rendered video.
  RecapResolution resolve(int sourceWidth, int sourceHeight) {
    if (sourceWidth <= 0 || sourceHeight <= 0) return this;
    final int shortSide = width < height ? width : height;
    int even(int value) {
      final int rounded = value < 2 ? 2 : value;
      return rounded.isEven ? rounded : rounded + 1;
    }

    if (sourceWidth == sourceHeight) {
      final int side = even(shortSide);
      return RecapResolution(
        id: id,
        label: '$side × $side',
        width: side,
        height: side,
      );
    }
    if (sourceWidth > sourceHeight) {
      final int h = even(shortSide);
      final int w = even((shortSide * sourceWidth / sourceHeight).round());
      return RecapResolution(
        id: id,
        label: '$w × $h',
        width: w,
        height: h,
      );
    }
    final int w = even(shortSide);
    final int h = even((shortSide * sourceHeight / sourceWidth).round());
    return RecapResolution(
      id: id,
      label: '$w × $h',
      width: w,
      height: h,
    );
  }
}

const List<RecapResolution> recapResolutions = <RecapResolution>[
  RecapResolution(id: '720p', label: '720 × 1280', width: 720, height: 1280),
  RecapResolution(id: '1080p', label: '1080 × 1920', width: 1080, height: 1920),
];

/// The five subtitle text animations offered by the live editor.
enum SubtitleAnimation { fade, slideUp, pop, typewriter, wave }

extension SubtitleAnimationInfo on SubtitleAnimation {
  String get id => switch (this) {
        SubtitleAnimation.fade => 'fade',
        SubtitleAnimation.slideUp => 'slide_up',
        SubtitleAnimation.pop => 'pop',
        SubtitleAnimation.typewriter => 'typewriter',
        SubtitleAnimation.wave => 'wave',
      };
}

SubtitleAnimation subtitleAnimationFromId(String id) {
  for (final SubtitleAnimation value in SubtitleAnimation.values) {
    if (value.id == id) return value;
  }
  return SubtitleAnimation.fade;
}

/// One keyframe of the camera motion. `time` is 0..1 across the clip.
class MotionKeyframe {
  const MotionKeyframe({
    required this.time,
    required this.scale,
    required this.dx,
    required this.dy,
    required this.rotation,
  });

  final double time;
  final double scale;
  final double dx;
  final double dy;
  final double rotation;

  Map<String, Object?> toMap() => <String, Object?>{
        'time': time,
        'scale': scale,
        'dx': dx,
        'dy': dy,
        'rotation': rotation,
      };
}

/// An Alight Motion-style camera preset made of keyframes.
class MotionPreset {
  const MotionPreset({
    required this.id,
    required this.name,
    required this.icon,
    required this.description,
    required this.keyframes,
    this.durationMs = 2000,
  });

  final String id;
  final String name;
  final IconData icon;
  final String description;
  final List<MotionKeyframe> keyframes;
  final int durationMs;
}

const List<MotionPreset> motionPresets = <MotionPreset>[
  MotionPreset(
    id: 'none',
    name: 'None',
    icon: Icons.block_rounded,
    description: 'No camera motion',
    keyframes: <MotionKeyframe>[],
  ),
  MotionPreset(
    id: 'zoom_in',
    name: 'Zoom In',
    icon: Icons.zoom_in_rounded,
    description: 'Slow push towards the subject',
    keyframes: <MotionKeyframe>[
      MotionKeyframe(time: 0, scale: 1, dx: 0, dy: 0, rotation: 0),
      MotionKeyframe(time: 1, scale: 1.18, dx: 0, dy: 0, rotation: 0),
    ],
  ),
  MotionPreset(
    id: 'zoom_out',
    name: 'Zoom Out',
    icon: Icons.zoom_out_rounded,
    description: 'Start close and reveal the scene',
    keyframes: <MotionKeyframe>[
      MotionKeyframe(time: 0, scale: 1.18, dx: 0, dy: 0, rotation: 0),
      MotionKeyframe(time: 1, scale: 1, dx: 0, dy: 0, rotation: 0),
    ],
  ),
  MotionPreset(
    id: 'pan_left',
    name: 'Pan Left',
    icon: Icons.west_rounded,
    description: 'Slide the frame to the left',
    keyframes: <MotionKeyframe>[
      MotionKeyframe(time: 0, scale: 1.08, dx: 0.08, dy: 0, rotation: 0),
      MotionKeyframe(time: 1, scale: 1.08, dx: -0.08, dy: 0, rotation: 0),
    ],
  ),
  MotionPreset(
    id: 'pan_right',
    name: 'Pan Right',
    icon: Icons.east_rounded,
    description: 'Slide the frame to the right',
    keyframes: <MotionKeyframe>[
      MotionKeyframe(time: 0, scale: 1.08, dx: -0.08, dy: 0, rotation: 0),
      MotionKeyframe(time: 1, scale: 1.08, dx: 0.08, dy: 0, rotation: 0),
    ],
  ),
  MotionPreset(
    id: 'ken_burns',
    name: 'Ken Burns',
    icon: Icons.open_with_rounded,
    description: 'Slow zoom and diagonal drift',
    keyframes: <MotionKeyframe>[
      MotionKeyframe(time: 0, scale: 1, dx: 0.05, dy: 0.03, rotation: 0),
      MotionKeyframe(time: 1, scale: 1.15, dx: -0.05, dy: -0.03, rotation: 0),
    ],
  ),
  MotionPreset(
    id: 'camera_shake',
    name: 'Camera Shake',
    icon: Icons.vibration_rounded,
    description: 'Short handheld shake at the start',
    keyframes: <MotionKeyframe>[
      MotionKeyframe(time: 0, scale: 1.04, dx: 0, dy: 0, rotation: 0),
      MotionKeyframe(time: 0.12, scale: 1.04, dx: 0.012, dy: -0.01, rotation: 0.8),
      MotionKeyframe(time: 0.24, scale: 1.04, dx: -0.014, dy: 0.012, rotation: -0.9),
      MotionKeyframe(time: 0.36, scale: 1.04, dx: 0.01, dy: 0.008, rotation: 0.5),
      MotionKeyframe(time: 0.48, scale: 1.04, dx: 0, dy: 0, rotation: 0),
      MotionKeyframe(time: 1, scale: 1.04, dx: 0, dy: 0, rotation: 0),
    ],
  ),
  MotionPreset(
    id: 'rotate',
    name: 'Rotate',
    icon: Icons.rotate_right_rounded,
    description: 'Subtle clockwise rotation',
    keyframes: <MotionKeyframe>[
      MotionKeyframe(time: 0, scale: 1.08, dx: 0, dy: 0, rotation: -2),
      MotionKeyframe(time: 1, scale: 1.08, dx: 0, dy: 0, rotation: 2),
    ],
  ),
  MotionPreset(
    id: 'punch_in',
    name: 'Punch In',
    icon: Icons.flash_on_rounded,
    description: 'Fast punch-in then settle',
    keyframes: <MotionKeyframe>[
      MotionKeyframe(time: 0, scale: 1, dx: 0, dy: 0, rotation: 0),
      MotionKeyframe(time: 0.35, scale: 1.26, dx: 0, dy: 0, rotation: 0),
      MotionKeyframe(time: 1, scale: 1.1, dx: 0, dy: 0, rotation: 0),
    ],
  ),
];
