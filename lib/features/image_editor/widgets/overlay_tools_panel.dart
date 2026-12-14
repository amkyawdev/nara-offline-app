/// Image / logo editing tools for the Recap page's live view.
///
/// The panel edits the shared [ImageEditorController] that the live preview and
/// the export read, so what you touch here is what the render burns in.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';

class OverlayToolsPanel extends StatefulWidget {
  const OverlayToolsPanel({super.key, required this.controller});

  final ImageEditorController controller;

  @override
  State<OverlayToolsPanel> createState() => OverlayToolsPanelState();
}

class OverlayToolsPanelState extends State<OverlayToolsPanel> {
  ImageEditorController get controller => widget.controller;

  /// Opens the full edit sheet (double tap on the live view).
  Future<void> openEditor() => _openEditor(context, context.palette);

  /// Opens the layer list (long press on the live view).
  Future<void> openLayers([OverlayItem? item]) =>
      _openLayers(context, context.palette, item);

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _card(
              p,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Image & Logo',
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: p.ink,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Undo',
                        onPressed: controller.canUndo ? controller.undo : null,
                        icon: const Icon(Icons.undo_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Redo',
                        onPressed: controller.canRedo ? controller.redo : null,
                        icon: const Icon(Icons.redo_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Safe area',
                        onPressed: controller.toggleSafeArea,
                        icon: Icon(
                          controller.safeArea
                              ? Icons.grid_on_rounded
                              : Icons.grid_off_rounded,
                          size: 18,
                          color: controller.safeArea ? p.teal : p.muted,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Live view ပေါ်မှာ ထိပြီး ရွှေ့/ချဲ့/လှည့်ပါ · နှစ်ချက်နှိပ် edit',
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 9.5,
                      color: p.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _toolbar(context, p),
                  if (controller.error != null)
                    _banner(controller.error!, true, p),
                  if (controller.notice != null && controller.error == null)
                    _banner(controller.notice!, false, p),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _selectedCard(context, p, l),
          ],
        );
      },
    );
  }

  Widget _card(NaraPalette p, {required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.ink.withValues(alpha: 0.06)),
      ),
      child: child,
    );
  }

  Widget _toolbar(BuildContext context, NaraPalette p) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        _tool(p, Icons.title_rounded, '+ Text', () => _pickTemplate(context, p)),
        _tool(p, Icons.image_outlined, '+ Image',
            () => controller.importImages(kind: OverlayKind.image)),
        _tool(p, Icons.workspaces_outline, '+ Logo',
            () => controller.importImages(kind: OverlayKind.logo)),
        _tool(p, Icons.photo_library_outlined, 'Library',
            () => _openLibrary(context, p)),
        _tool(p, Icons.layers_outlined, 'Layers',
            () => _openLayers(context, p, null)),
        _tool(p, Icons.delete_outline_rounded, 'Delete',
            controller.selected == null ? null : controller.deleteSelected),
      ],
    );
  }

  Widget _tool(NaraPalette p, IconData icon, String label, VoidCallback? onTap) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        textStyle: const TextStyle(fontSize: 10.5),
      ),
      icon: Icon(icon, size: 14),
      label: Text(label),
    );
  }

  Widget _banner(String text, bool error, NaraPalette p) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          color: error ? Colors.redAccent : p.teal,
        ),
      ),
    );
  }

  Widget _selectedCard(BuildContext context, NaraPalette p, L10n l) {
    final OverlayItem? item = controller.selected;
    if (item == null) {
      return Text(
        'Object မရွေးရသေးပါ — live view မှာ ထိလိုက်ပါ။',
        style: TextStyle(
          fontFamily: l.isMyanmar ? kMyanmarFont : null,
          fontSize: 10,
          color: p.muted,
        ),
      );
    }
    return _card(
      p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  item.kind == OverlayKind.textBox
                      ? 'Text · ${item.template.label}'
                      : item.kind == OverlayKind.logo
                          ? 'Logo · ${item.mask.label}'
                          : 'Image · ${item.mask.label}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
              IconButton(
                onPressed: controller.toggleLock,
                tooltip: item.locked ? 'Unlock' : 'Lock',
                icon: Icon(
                  item.locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                  size: 17,
                  color: item.locked ? p.gold : p.muted,
                ),
              ),
              IconButton(
                onPressed: controller.duplicateSelected,
                tooltip: 'Duplicate',
                icon: const Icon(Icons.copy_rounded, size: 17),
              ),
              IconButton(
                onPressed: controller.bringForward,
                tooltip: 'Bring forward',
                icon: const Icon(Icons.flip_to_front_rounded, size: 17),
              ),
              IconButton(
                onPressed: controller.sendBackward,
                tooltip: 'Send backward',
                icon: const Icon(Icons.flip_to_back_rounded, size: 17),
              ),
              IconButton(
                onPressed: controller.snapSelected,
                tooltip: 'Snap to centre',
                icon: const Icon(Icons.center_focus_strong_rounded, size: 17),
              ),
            ],
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _openEditor(context, p),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(32),
                    textStyle: const TextStyle(fontSize: 11),
                  ),
                  icon: const Icon(Icons.tune_rounded, size: 15),
                  label: const Text('Image Editor'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: controller.deleteSelected,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(32),
                    textStyle: const TextStyle(fontSize: 11),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 15),
                  label: const Text('Delete'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickTemplate(BuildContext context, NaraPalette p) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext sheet) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Text Cover Template',
              style: TextStyle(fontWeight: FontWeight.w800, color: p.ink),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final OverlayTemplate template in OverlayTemplate.values)
                  ActionChip(
                    avatar: Icon(_templateIcon(template), size: 16),
                    label: Text(template.label),
                    onPressed: () {
                      controller.addText(template);
                      Navigator.of(sheet).pop();
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _templateIcon(OverlayTemplate template) {
    switch (template) {
      case OverlayTemplate.rounded:
        return Icons.rounded_corner_rounded;
      case OverlayTemplate.square:
        return Icons.crop_square_rounded;
      case OverlayTemplate.pill:
        return Icons.medication_liquid_rounded;
      case OverlayTemplate.gradient:
        return Icons.gradient_rounded;
      case OverlayTemplate.glass:
        return Icons.blur_on_rounded;
    }
  }

  Future<void> _openLibrary(BuildContext context, NaraPalette p) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.cream,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.9,
        builder: (BuildContext context, ScrollController scroll) {
          return AnimatedBuilder(
            animation: controller,
            builder: (BuildContext context, Widget? _) {
              final List<OverlayAsset> assets = controller.library;
              return ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Image Library',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: p.ink,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            controller.importImages(kind: OverlayKind.image),
                        icon: const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 16,
                        ),
                        label: const Text('Import'),
                      ),
                    ],
                  ),
                  if (assets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'PNG / JPG / WEBP တင်ထားတာ မရှိသေးပါ။',
                        style: TextStyle(fontSize: 11, color: p.muted),
                      ),
                    )
                  else
                    GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      children: <Widget>[
                        for (final OverlayAsset asset in assets)
                          InkWell(
                            onTap: () {
                              controller.addAsset(asset);
                              Navigator.of(sheet).pop();
                            },
                            onLongPress: () => controller.removeAsset(asset),
                            child: Container(
                              decoration: BoxDecoration(
                                color: p.card,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: p.ink.withValues(alpha: 0.08),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: <Widget>[
                                  Expanded(
                                    child: Image.file(
                                      File(asset.path),
                                      fit: BoxFit.contain,
                                      width: double.infinity,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.broken_image_outlined,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 3,
                                    ),
                                    child: Text(
                                      asset.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 8.5,
                                        color: p.muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'နှိပ်ရင် ထည့်မယ် · ဖိထားရင် ဖျက်မယ်',
                    style: TextStyle(fontSize: 9.5, color: p.muted),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openLayers(
    BuildContext context,
    NaraPalette p,
    OverlayItem? target,
  ) async {
    if (target != null) controller.select(target.id);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext sheet) => AnimatedBuilder(
        animation: controller,
        builder: (BuildContext context, Widget? _) {
          final List<OverlayItem> items = controller.overlays;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Layers (${items.length})',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: controller.clearAll,
                      child: const Text('Clear'),
                    ),
                  ],
                ),
                if (items.isEmpty)
                  Text(
                    'Layer မရှိသေးပါ။',
                    style: TextStyle(fontSize: 11, color: p.muted),
                  ),
                for (int i = items.length - 1; i >= 0; i--)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    selected: items[i].id == controller.selectedId,
                    leading: Icon(
                      items[i].kind == OverlayKind.textBox
                          ? Icons.title_rounded
                          : items[i].kind == OverlayKind.logo
                              ? Icons.workspaces_outline
                              : Icons.image_outlined,
                      size: 18,
                    ),
                    title: Text(
                      items[i].kind == OverlayKind.textBox
                          ? (items[i].text.isEmpty ? 'Text' : items[i].text)
                          : items[i].kind == OverlayKind.logo
                              ? 'Logo'
                              : 'Image',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                    subtitle: Text(
                      items[i].locked ? 'locked' : 'z ${i + 1}',
                      style: const TextStyle(fontSize: 9.5),
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        items[i].locked
                            ? Icons.lock_rounded
                            : Icons.lock_open_rounded,
                        size: 16,
                      ),
                      onPressed: () {
                        controller.select(items[i].id);
                        controller.toggleLock();
                      },
                    ),
                    onTap: () => controller.select(items[i].id),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openEditor(BuildContext context, NaraPalette p) async {
    if (controller.selected == null) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.cream,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.68,
        maxChildSize: 0.92,
        builder: (BuildContext context, ScrollController scroll) {
          return AnimatedBuilder(
            animation: controller,
            builder: (BuildContext context, Widget? _) {
              final OverlayItem? current = controller.selected;
              if (current == null) return const SizedBox.shrink();
              return ListView(
                controller: scroll,
                padding: EdgeInsets.fromLTRB(
                  16,
                  14,
                  16,
                  24 + MediaQuery.of(context).viewInsets.bottom,
                ),
                children: <Widget>[
                  Text(
                    current.kind == OverlayKind.textBox
                        ? 'TEXT COVER'
                        : current.kind == OverlayKind.logo
                            ? 'LOGO EDITOR'
                            : 'IMAGE EDITOR',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w800,
                      color: p.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (current.kind == OverlayKind.textBox)
                    ..._textControls(current, p)
                  else
                    ..._imageControls(current, p),
                  const SizedBox(height: 10),
                  ..._commonControls(current, p),
                ],
              );
            },
          );
        },
      ),
    );
  }

  List<Widget> _textControls(OverlayItem item, NaraPalette p) {
    return <Widget>[
      TextFormField(
        initialValue: item.text,
        maxLines: 3,
        style: const TextStyle(fontSize: 13),
        decoration: const InputDecoration(
          labelText: 'Text',
          isDense: true,
          border: OutlineInputBorder(),
        ),
        onChanged: (String value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(text: value),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        children: <Widget>[
          for (final OverlayTemplate template in OverlayTemplate.values)
            ChoiceChip(
              label: Text(template.label, style: const TextStyle(fontSize: 10)),
              selected: item.template == template,
              onSelected: (_) => controller.updateSelected(
                (OverlayItem current) => current.copyWith(template: template),
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      _slider(
        p,
        'Text size',
        item.textSize,
        0.015,
        0.14,
        (double value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(textSize: value),
        ),
      ),
      _swatches(
        p,
        'Text colour',
        item.textColor,
        (int colour) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(textColor: colour),
        ),
      ),
      _swatches(
        p,
        'Fill',
        item.fillColor,
        (int colour) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(fillColor: colour),
        ),
      ),
      if (item.template == OverlayTemplate.gradient) ...<Widget>[
        _swatches(
          p,
          'Gradient start',
          item.gradientStart,
          (int colour) => controller.updateSelected(
            (OverlayItem current) => current.copyWith(gradientStart: colour),
          ),
        ),
        _swatches(
          p,
          'Gradient end',
          item.gradientEnd,
          (int colour) => controller.updateSelected(
            (OverlayItem current) => current.copyWith(gradientEnd: colour),
          ),
        ),
      ],
      _slider(
        p,
        'Corner radius',
        item.corner,
        0,
        0.5,
        (double value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(corner: value),
        ),
      ),
      Row(
        children: <Widget>[
          for (final String align in <String>['left', 'center', 'right'])
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(align, style: const TextStyle(fontSize: 10)),
                selected: item.align == align,
                onSelected: (_) => controller.updateSelected(
                  (OverlayItem current) => current.copyWith(align: align),
                ),
              ),
            ),
          const Spacer(),
          FilterChip(
            label: const Text('Bold', style: TextStyle(fontSize: 10)),
            selected: item.bold,
            onSelected: (bool value) => controller.updateSelected(
              (OverlayItem current) => current.copyWith(bold: value),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _imageControls(OverlayItem item, NaraPalette p) {
    return <Widget>[
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (final OverlayMask mask in OverlayMask.values)
            ChoiceChip(
              label: Text(mask.label, style: const TextStyle(fontSize: 10)),
              selected: item.mask == mask,
              onSelected: (_) => controller.updateSelected(
                (OverlayItem current) => current.copyWith(mask: mask),
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        children: <Widget>[
          ChoiceChip(
            label: const Text('Cover', style: TextStyle(fontSize: 10)),
            selected: item.fit == 'cover',
            onSelected: (_) => controller.updateSelected(
              (OverlayItem current) => current.copyWith(fit: 'cover'),
            ),
          ),
          ChoiceChip(
            label: const Text('Contain', style: TextStyle(fontSize: 10)),
            selected: item.fit == 'contain',
            onSelected: (_) => controller.updateSelected(
              (OverlayItem current) => current.copyWith(fit: 'contain'),
            ),
          ),
          FilterChip(
            label: const Text('Aspect lock', style: TextStyle(fontSize: 10)),
            selected: item.aspectLock,
            onSelected: (bool value) => controller.updateSelected(
              (OverlayItem current) => current.copyWith(aspectLock: value),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        children: <Widget>[
          OutlinedButton.icon(
            onPressed: () => controller.updateSelected(
              (OverlayItem current) =>
                  current.copyWith(rotation: (current.rotation + 90) % 360),
            ),
            icon: const Icon(Icons.rotate_90_degrees_cw_rounded, size: 15),
            label: const Text('Rotate', style: TextStyle(fontSize: 10)),
          ),
          OutlinedButton.icon(
            onPressed: () => controller.updateSelected(
              (OverlayItem current) => current.copyWith(flipH: !current.flipH),
            ),
            icon: const Icon(Icons.flip_rounded, size: 15),
            label: const Text('Flip H', style: TextStyle(fontSize: 10)),
          ),
          OutlinedButton.icon(
            onPressed: () => controller.updateSelected(
              (OverlayItem current) => current.copyWith(flipV: !current.flipV),
            ),
            icon: const Icon(Icons.flip_camera_android_rounded, size: 15),
            label: const Text('Flip V', style: TextStyle(fontSize: 10)),
          ),
          OutlinedButton.icon(
            onPressed: () => controller.updateSelected(
              (OverlayItem current) => current.copyWith(zoom: 1, rotation: 0),
            ),
            icon: const Icon(Icons.restart_alt_rounded, size: 15),
            label: const Text('Reset', style: TextStyle(fontSize: 10)),
          ),
        ],
      ),
      const SizedBox(height: 4),
      _slider(
        p,
        'Zoom',
        item.zoom,
        1,
        3,
        (double value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(zoom: value),
        ),
      ),
      _slider(
        p,
        'Rotation',
        item.rotation,
        -180,
        180,
        (double value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(rotation: value),
        ),
      ),
      _swatches(
        p,
        'Border colour',
        item.borderColor,
        (int colour) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(borderColor: colour),
        ),
      ),
    ];
  }

  List<Widget> _commonControls(OverlayItem item, NaraPalette p) {
    return <Widget>[
      _slider(
        p,
        'Opacity',
        item.opacity,
        0.05,
        1,
        (double value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(opacity: value),
        ),
      ),
      _slider(
        p,
        'Width',
        item.w,
        0.05,
        1,
        (double value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(w: value),
        ),
      ),
      _slider(
        p,
        'Height',
        item.h,
        0.03,
        1,
        (double value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(h: value),
        ),
      ),
      _slider(
        p,
        'Border width',
        item.borderWidth,
        0,
        0.02,
        (double value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(borderWidth: value),
        ),
      ),
      _slider(
        p,
        'Shadow blur',
        item.shadowBlur,
        0,
        0.05,
        (double value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(shadowBlur: value),
        ),
      ),
      _slider(
        p,
        'Shadow opacity',
        item.shadowOpacity,
        0,
        1,
        (double value) => controller.updateSelected(
          (OverlayItem current) => current.copyWith(shadowOpacity: value),
        ),
      ),
    ];
  }

  Widget _slider(
    NaraPalette p,
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 92,
          child: Text(label, style: TextStyle(fontSize: 10.5, color: p.muted)),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChangeStart: (_) => controller.beginGesture(),
            onChanged: onChanged,
            onChangeEnd: (_) => controller.endGesture(),
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            value.toStringAsFixed(2),
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 9.5, color: p.muted),
          ),
        ),
      ],
    );
  }

  Widget _swatches(
    NaraPalette p,
    String label,
    int selected,
    ValueChanged<int> onPick,
  ) {
    const List<int> colours = <int>[
      0xFFFFFFFF,
      0xFF000000,
      0xFF00BFA5,
      0xFF7C4DFF,
      0xFFFFC107,
      0xFFFF5252,
      0xFF2196F3,
      0x00000000,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(label, style: TextStyle(fontSize: 10.5, color: p.muted)),
          ),
          for (final int colour in colours)
            Padding(
              padding: const EdgeInsets.only(right: 5),
              child: InkWell(
                onTap: () => onPick(colour),
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: Color(colour),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colour == selected
                          ? p.teal
                          : p.ink.withValues(alpha: 0.2),
                      width: colour == selected ? 2 : 1,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
