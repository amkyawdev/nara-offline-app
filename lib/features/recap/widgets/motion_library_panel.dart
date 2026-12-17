import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/recap/models/recap_catalog.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';

class MotionLibraryItem {
  const MotionLibraryItem({
    required this.id,
    required this.label,
    required this.kind,
    required this.render,
    this.size,
  });

  final String id;
  final String label;
  final String kind;
  final String render;
  final double? size;
}

class MotionLibraryGroup {
  const MotionLibraryGroup({required this.title, required this.items});

  final String title;
  final List<MotionLibraryItem> items;
}

class MotionLibraryCategory {
  const MotionLibraryCategory({
    required this.id,
    required this.title,
    required this.groups,
  });

  final String id;
  final String title;
  final List<MotionLibraryGroup> groups;
}

class MotionLibrary {
  const MotionLibrary(this.categories);

  final List<MotionLibraryCategory> categories;

  static Future<MotionLibrary> load() async {
    final String raw = await rootBundle.loadString(
      'assets/data/motion_presets.json',
    );
    final Map<String, dynamic> json = jsonDecode(raw) as Map<String, dynamic>;
    final List<MotionLibraryCategory>
    categories = (json['categories'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map((Map<String, dynamic> category) {
          final List<MotionLibraryGroup> groups =
              (category['groups'] as List<dynamic>? ?? const <dynamic>[])
                  .whereType<Map<String, dynamic>>()
                  .map((Map<String, dynamic> group) {
                    final List<MotionLibraryItem> items =
                        (group['items'] as List<dynamic>? ?? const <dynamic>[])
                            .whereType<Map<String, dynamic>>()
                            .map(
                              (Map<String, dynamic> item) => MotionLibraryItem(
                                id: '${item['id'] ?? ''}',
                                label: '${item['label'] ?? ''}',
                                kind: '${item['kind'] ?? 'fx'}',
                                render: '${item['render'] ?? item['id'] ?? ''}',
                                size: (item['size'] as num?)?.toDouble(),
                              ),
                            )
                            .toList(growable: false);
                    return MotionLibraryGroup(
                      title: '${group['title'] ?? ''}',
                      items: items,
                    );
                  })
                  .toList(growable: false);
          return MotionLibraryCategory(
            id: '${category['id'] ?? ''}',
            title: '${category['title'] ?? ''}',
            groups: groups,
          );
        })
        .toList(growable: false);
    return MotionLibrary(categories);
  }
}

/// Native SVG card grid for the four Motion Editing Studio categories.
class MotionLibraryPanel extends StatefulWidget {
  const MotionLibraryPanel({super.key, required this.controller});

  final RecapController controller;

  @override
  State<MotionLibraryPanel> createState() => _MotionLibraryPanelState();
}

class _MotionLibraryPanelState extends State<MotionLibraryPanel> {
  late final Future<MotionLibrary> _library = MotionLibrary.load();
  int _categoryIndex = 0;

  RecapController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_sync);
  }

  @override
  void dispose() {
    c.removeListener(_sync);
    super.dispose();
  }

  void _sync() {
    if (mounted) setState(() {});
  }

  String _categorySvg(String id) => switch (id) {
    'text' => 'text',
    'cinema' => 'effects',
    'camera' => 'camera',
    'particles' => 'ai',
    _ => 'motion',
  };

  String _itemSvg(MotionLibraryItem item) => switch (item.kind) {
    'text' => 'text',
    'style' => 'style',
    'camera' => 'camera',
    'keyframe' => 'timeline',
    _ => switch (item.render) {
      'film_look' || 'scene_transitions' => 'movie',
      'light_effects' || 'particle_effects' => 'ai',
      'video_overlay' => 'image',
      'day_dial' || 'grade_slider' || 'cinematic_colours' => 'style',
      _ => 'effects',
    },
  };

  bool _selected(MotionLibraryItem item) {
    return switch (item.kind) {
      'text' => c.subtitleAnimation == item.render,
      'style' =>
        item.size != null && (c.subtitleSize - item.size!).abs() < 0.004,
      'camera' => c.selectedMotionId == item.render,
      'keyframe' => c.motionCustom,
      _ => c.selectedEffectIds.contains(item.render),
    };
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return FutureBuilder<MotionLibrary>(
      future: _library,
      builder: (BuildContext context, AsyncSnapshot<MotionLibrary> snapshot) {
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final List<MotionLibraryCategory> categories =
            snapshot.data!.categories;
        if (categories.isEmpty) return const SizedBox.shrink();
        final int index = _categoryIndex.clamp(0, categories.length - 1);
        final MotionLibraryCategory category = categories[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (BuildContext context, int tab) {
                  final bool on = tab == index;
                  return ChoiceChip(
                    avatar: NaraSvg(
                      _categorySvg(categories[tab].id),
                      size: 16,
                      color: on ? p.onTeal : p.muted,
                    ),
                    label: Text(categories[tab].title),
                    selected: on,
                    onSelected: (_) => setState(() => _categoryIndex = tab),
                    selectedColor: p.teal,
                    labelStyle: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: on ? p.onTeal : p.ink,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            for (final MotionLibraryGroup group in category.groups) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Text(
                  group.title,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                    color: p.muted,
                  ),
                ),
              ),
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints box) {
                  const double gap = 6;
                  final double width = (box.maxWidth - gap * 2) / 3;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: <Widget>[
                      for (final MotionLibraryItem item in group.items)
                        _MotionCard(
                          width: width,
                          label: item.label,
                          svg: _itemSvg(item),
                          selected: _selected(item),
                          onTap: c.busy ? null : () => _openItem(item),
                        ),
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _openItem(MotionLibraryItem item) async {
    switch (item.kind) {
      case 'text':
        await _openText(item);
      case 'style':
        await _openStyle(item);
      case 'camera':
        await _openCamera(item);
      case 'keyframe':
        await _openKeyframes(item);
      default:
        await _openEffect(item);
    }
  }

  Future<void> _openText(MotionLibraryItem item) async {
    await showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            NaraSheetHeader(
              title: 'Text — ${item.label}',
              subtitle: 'Subtitle animation ကို ဒီစာသားနဲ့ ပြောင်းမယ်',
              svg: 'text',
            ),
            Text(
              '${item.label} ကို စာတန်းထိုး အားလုံးမှာ သုံးပါမယ်။',
              style: TextStyle(fontSize: 11.5, color: context.palette.muted),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  c.setSubtitleAnimation(item.render);
                  Navigator.of(sheet).pop();
                },
                child: const Text('Apply'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openStyle(MotionLibraryItem item) async {
    double size = (item.size ?? c.subtitleSize).clamp(0.03, 0.10);
    await showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) {
          final NaraPalette p = context.palette;
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                NaraSheetHeader(
                  title: 'Style — ${item.label}',
                  subtitle: 'စာတန်း အရွယ်အစား ချိန်ပါ',
                  svg: 'style',
                ),
                Row(
                  children: <Widget>[
                    Text(
                      'Size',
                      style: TextStyle(fontSize: 11, color: p.muted),
                    ),
                    Expanded(
                      child: Slider(
                        value: size,
                        min: 0.03,
                        max: 0.10,
                        divisions: 14,
                        onChanged: (double value) =>
                            setLocal(() => size = value),
                      ),
                    ),
                    Text(
                      '${(size * 100).toStringAsFixed(1)}%',
                      style: TextStyle(fontSize: 11, color: p.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      c.setSubtitleSize(size);
                      Navigator.of(sheet).pop();
                    },
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openCamera(MotionLibraryItem item) async {
    double intensity = c.motionIntensity.clamp(0.2, 1.0);
    double duration = c.motionDurationMs.toDouble();
    await showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                NaraSheetHeader(
                  title: 'Camera — ${item.label}',
                  subtitle: 'Intensity နဲ့ duration ချိန်ပါ',
                  svg: 'camera',
                ),
                _sliderRow(
                  context,
                  'Intensity',
                  '${(intensity * 100).round()}%',
                  intensity,
                  0.2,
                  1.0,
                  (double value) => setLocal(() => intensity = value),
                ),
                _sliderRow(
                  context,
                  'Duration',
                  '${(duration / 1000).toStringAsFixed(1)}s',
                  duration,
                  500,
                  8000,
                  (double value) => setLocal(() => duration = value),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      c.applyMotionEffect(
                        presetId: item.render,
                        intensity: intensity,
                        durationMs: duration.round(),
                      );
                      Navigator.of(sheet).pop();
                    },
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openEffect(MotionLibraryItem item) async {
    bool enabled = c.selectedEffectIds.contains(item.render);
    double strength = c.effectIntensity;
    await showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                NaraSheetHeader(
                  title: 'Effect — ${item.label}',
                  subtitle: 'Strength ချိန်ပါ',
                  svg: 'effects',
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: enabled,
                  onChanged: (bool value) => setLocal(() => enabled = value),
                  title: const Text(
                    'Enable this effect',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                _sliderRow(
                  context,
                  'Strength',
                  '${(strength * 100).round()}%',
                  strength,
                  0,
                  1,
                  (double value) => setLocal(() => strength = value),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      c.setEffectIntensity(strength);
                      if (enabled !=
                          c.selectedEffectIds.contains(item.render)) {
                        c.toggleEffect(item.render);
                      }
                      Navigator.of(sheet).pop();
                    },
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openKeyframes(MotionLibraryItem item) async {
    final List<MotionKeyframe> current = c.motionKeyframes;
    double startScale = current.isNotEmpty ? current.first.scale : 1;
    double endScale = current.length > 1 ? current.last.scale : 1.2;
    double rotation = current.length > 1 ? current.last.rotation : 0;
    double dx = current.length > 1 ? current.last.dx : 0;
    double dy = current.length > 1 ? current.last.dy : 0;
    await showNaraSheet<void>(
      context,
      tall: true,
      builder: (BuildContext sheet) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  NaraSheetHeader(
                    title: 'Keyframes — ${item.label}',
                    subtitle: 'Start/End scale · rotation · move',
                    svg: 'timeline',
                  ),
                  _sliderRow(
                    context,
                    'Start scale',
                    startScale.toStringAsFixed(2),
                    startScale,
                    0.6,
                    2,
                    (double v) => setLocal(() => startScale = v),
                  ),
                  _sliderRow(
                    context,
                    'End scale',
                    endScale.toStringAsFixed(2),
                    endScale,
                    0.6,
                    2,
                    (double v) => setLocal(() => endScale = v),
                  ),
                  _sliderRow(
                    context,
                    'Rotation',
                    '${rotation.round()}°',
                    rotation,
                    -180,
                    180,
                    (double v) => setLocal(() => rotation = v),
                  ),
                  _sliderRow(
                    context,
                    'Move X',
                    dx.toStringAsFixed(2),
                    dx,
                    -0.4,
                    0.4,
                    (double v) => setLocal(() => dx = v),
                  ),
                  _sliderRow(
                    context,
                    'Move Y',
                    dy.toStringAsFixed(2),
                    dy,
                    -0.4,
                    0.4,
                    (double v) => setLocal(() => dy = v),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        c.applyMotionEffect(
                          presetId: 'none',
                          intensity: c.motionIntensity,
                          durationMs: c.motionDurationMs,
                          keyframes: <MotionKeyframe>[
                            MotionKeyframe(
                              time: 0,
                              scale: startScale,
                              dx: 0,
                              dy: 0,
                              rotation: 0,
                            ),
                            MotionKeyframe(
                              time: 1,
                              scale: endScale,
                              dx: dx,
                              dy: dy,
                              rotation: rotation,
                            ),
                          ],
                        );
                        Navigator.of(sheet).pop();
                      },
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _sliderRow(
    BuildContext context,
    String label,
    String value,
    double current,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    final NaraPalette p = context.palette;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 72,
          child: Text(label, style: TextStyle(fontSize: 10.5, color: p.muted)),
        ),
        Expanded(
          child: Slider(
            value: current.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 10.5, color: p.muted),
          ),
        ),
      ],
    );
  }
}

class _MotionCard extends StatelessWidget {
  const _MotionCard({
    required this.width,
    required this.label,
    required this.svg,
    required this.selected,
    this.onTap,
  });

  final double width;
  final String label;
  final String svg;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return SizedBox(
      width: width,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? p.teal.withValues(alpha: 0.14) : p.cream,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? p.teal : p.ink.withValues(alpha: 0.08),
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                NaraSvg(svg, size: 17, color: selected ? p.teal : p.muted),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 8.5,
                    height: 1.15,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? p.teal : p.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
