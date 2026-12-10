/// Zero ONNX recap catalog: prompt templates, effects and output styles.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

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
