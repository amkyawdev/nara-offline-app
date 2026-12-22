/// Image / logo editing tools for the Recap page's live view.
///
/// The panel edits the shared [ImageEditorController] that the live preview and
/// the export read, so what you touch here is what the render burns in.
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/version.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/app/pixel_ui.dart';

class OverlayToolsPanel extends StatefulWidget {
  const OverlayToolsPanel({
    super.key,
    required this.controller,
    this.onIntroAdded,
    this.onTargetChanged,
    this.layoutTarget = 'subtitle',
  });

  final ImageEditorController controller;

  /// Called after a template is added so the preview can jump to its start.
  final VoidCallback? onIntroAdded;

  /// Selects which element the live-view drag/pinch moves.
  final ValueChanged<String>? onTargetChanged;

  /// The live-view target; the editor follows it so "Logo" edits the logo.
  final String layoutTarget;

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
        final OverlayItem? wanted = _targetItem();
        if (wanted != null && wanted.id != controller.selectedId) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (controller.selectedId != wanted.id) {
              controller.select(wanted.id);
            }
          });
        }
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
                        child: Row(
                          children: <Widget>[
                            Text(
                              'Image & Logo',
                              style: TextStyle(
                                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: p.ink,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'v$kAppVersion',
                              style: TextStyle(
                                fontSize: 9,
                                color: p.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Undo',
                        onPressed: controller.canUndo ? controller.undo : null,
                        icon: const PixelIcon(Icons.undo_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Redo',
                        onPressed: controller.canRedo ? controller.redo : null,
                        icon: const PixelIcon(Icons.redo_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Library',
                        onPressed: () => _openLibrary(context, p),
                        icon: const PixelIcon(Icons.photo_library_outlined, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Layers',
                        onPressed: () => _openLayers(context, p, null),
                        icon: const PixelIcon(Icons.layers_outlined, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Safe area',
                        onPressed: controller.toggleSafeArea,
                        icon: PixelIcon(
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
                    'ရွှေ့/ချဲ့ရန် — အပေါ်က target မှာ Text cover / Logo ရွေးပြီး '
                    'ဗီဒီယိုပေါ် ဆွဲပါ (Title/Watermark လိုပဲ) · နှစ်ချက်နှိပ် edit',
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 9.5,
                      color: p.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _toolbar(context, p),
                  const SizedBox(height: 6),
                  Builder(
                    builder: (BuildContext context) {
                      final int templates = controller.overlays
                          .where((OverlayItem item) =>
                              item.kind == OverlayKind.textBox ||
                              item.introMs > 0)
                          .length;
                      final int logos = controller.overlays
                          .where((OverlayItem item) =>
                              item.kind != OverlayKind.textBox &&
                              item.introMs == 0)
                          .length;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Template: $templates · Logo: $logos · '
                            'Total: ${controller.overlays.length}',
                            style: TextStyle(fontSize: 9.5, color: p.muted),
                          ),
                          if (logos == 0)
                            Text(
                              'Logo မရှိသေးပါ — "Logo" နှိပ်ပြီး ပုံတင်ပါ။ '
                              'မတင်ရင် ဒီနေရာမှာ status ပြပါမယ်။',
                              style: TextStyle(
                                fontSize: 9.5,
                                color: p.gold,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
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
        _tool(p, Icons.dashboard_customize_outlined, 'Template', () async {
          final bool added = await controller.importImages(
            kind: OverlayKind.image,
            template: true,
          );
          if (!added) return;
          widget.onTargetChanged?.call('template');
          widget.onIntroAdded?.call();
        }),
        _tool(p, Icons.workspaces_outline, 'Logo', () async {
          final bool added =
              await controller.importImages(kind: OverlayKind.logo);
          if (!added) return;
          widget.onTargetChanged?.call('logo');
        }),
        _tool(p, Icons.title_rounded, 'Text cover',
            () => _pickTemplate(context, p)),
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
      icon: PixelIcon(icon, size: 14),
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

  /// The item the current live-view target refers to.
  OverlayItem? _targetItem() {
    final String target = widget.layoutTarget;
    if (target == 'logo') {
      for (final OverlayItem item in controller.overlays.reversed) {
        if (item.kind != OverlayKind.textBox && item.introMs == 0) return item;
      }
      return null;
    }
    if (target == 'template') {
      for (final OverlayItem item in controller.overlays.reversed) {
        if (item.kind == OverlayKind.textBox || item.introMs > 0) return item;
      }
      return null;
    }
    return controller.selected;
  }

  Widget _selectedCard(BuildContext context, NaraPalette p, L10n l) {
    final OverlayItem? item = _targetItem();
    if (item == null && (widget.layoutTarget == 'logo' ||
        widget.layoutTarget == 'template')) {
      final bool logo = widget.layoutTarget == 'logo';
      return _card(
        p,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              logo ? 'Logo မရှိသေးပါ' : 'Template မရှိသေးပါ',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              logo
                  ? 'အပေါ်က "Logo" နှိပ်ပြီး ပုံတင်ပါ။ တင်ပြီးရင် ဒီနေရာမှာ '
                      'frame ၅ မျိုး ရွေးလို့ရမယ်။'
                  : 'အပေါ်က "Template" နှိပ်ပြီး ပုံတင်ပါ။',
              style: TextStyle(fontSize: 10, height: 1.5, color: p.muted),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final bool added = await controller.importImages(
                    kind: logo ? OverlayKind.logo : OverlayKind.image,
                    template: !logo,
                  );
                  if (!added) return;
                  widget.onTargetChanged?.call(logo ? 'logo' : 'template');
                  if (!logo) widget.onIntroAdded?.call();
                },
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(32),
                  textStyle: const TextStyle(fontSize: 11),
                ),
                icon: const PixelIcon(Icons.add_photo_alternate_outlined, size: 15),
                label: Text(logo ? 'Logo တင်မည်' : 'Template တင်မည်'),
              ),
            ),
          ],
        ),
      );
    }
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
                icon: PixelIcon(
                  item.locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                  size: 17,
                  color: item.locked ? p.gold : p.muted,
                ),
              ),
              IconButton(
                onPressed: controller.duplicateSelected,
                tooltip: 'Duplicate',
                icon: const PixelIcon(Icons.copy_rounded, size: 17),
              ),
              IconButton(
                onPressed: controller.bringForward,
                tooltip: 'Bring forward',
                icon: const PixelIcon(Icons.flip_to_front_rounded, size: 17),
              ),
              IconButton(
                onPressed: controller.sendBackward,
                tooltip: 'Send backward',
                icon: const PixelIcon(Icons.flip_to_back_rounded, size: 17),
              ),
              IconButton(
                onPressed: controller.snapSelected,
                tooltip: 'Snap to centre',
                icon: const PixelIcon(Icons.center_focus_strong_rounded, size: 17),
              ),
            ],
          ),
          if (item.kind != OverlayKind.textBox)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: controller.updateSelectedImage,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(30),
                    textStyle: const TextStyle(fontSize: 10.5),
                  ),
                  icon: const PixelIcon(Icons.swap_horiz_rounded, size: 15),
                  label: const Text('Update image'),
                ),
              ),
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
                  icon: const PixelIcon(Icons.tune_rounded, size: 15),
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
                  icon: const PixelIcon(Icons.delete_outline_rounded, size: 15),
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
      barrierColor: Colors.black.withValues(alpha: 0.70),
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
            Text(
              'Template တစ်ခု ရွေးရင် ဗီဒီယို အစမှာ ၂.၅ စက္ကန့် အလိုအလျောက် ပြပါမယ်။',
              style: TextStyle(fontSize: 10, color: p.muted),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final OverlayTemplate template in OverlayTemplate.values)
                  _designCard(
                    p: p,
                    label: template.label,
                    selected: false,
                    onTap: () {
                      controller.addText(template);
                      Navigator.of(sheet).pop();
                    },
                    child: _ShapePreview(template: template),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }


  Future<void> _openLibrary(BuildContext context, NaraPalette p) async {
    await showModalBottomSheet<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.70),
      backgroundColor: p.cream,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.45,
        maxChildSize: 0.85,
        builder: (BuildContext context, ScrollController scroll) {
          return AnimatedBuilder(
            animation: controller,
            builder: (BuildContext context, Widget? _) {
              final List<OverlayAsset> assets = controller.library;
              return ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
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
                        icon: const PixelIcon(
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
                            onLongPress: () => _assetMenu(context, p, asset),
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
      barrierColor: Colors.black.withValues(alpha: 0.70),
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
                      icon: PixelIcon(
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
      barrierColor: Colors.black.withValues(alpha: 0.70),
      backgroundColor: p.cream,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.26,
        maxChildSize: 0.55,
        builder: (BuildContext context, ScrollController scroll) {
          return AnimatedBuilder(
            animation: controller,
            builder: (BuildContext context, Widget? _) {
              final OverlayItem? current = controller.selected;
              if (current == null) return const SizedBox.shrink();
              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                controller: scroll,
                padding: EdgeInsets.fromLTRB(
                  10,
                  4,
                  10,
                  10 + MediaQuery.of(context).viewInsets.bottom,
                ),
                children: <Widget>[
                  Center(
                    child: Container(
                      width: 34,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 6),
                      decoration: BoxDecoration(
                        color: p.ink.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          current.kind == OverlayKind.textBox
                              ? 'TEXT COVER'
                              : current.kind == OverlayKind.logo
                                  ? 'LOGO FRAME'
                                  : current.introMs > 0
                                      ? 'TEMPLATE'
                                      : 'IMAGE',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.1,
                            fontWeight: FontWeight.w800,
                            color: p.muted,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.of(sheet).pop(),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: p.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (current.kind == OverlayKind.textBox)
                    ..._textControls(current, p)
                  else if (current.kind == OverlayKind.logo)
                    ..._logoControls(current, p)
                  else
                    ..._imageControls(current, p),
                  const SizedBox(height: 8),
                  ..._commonControls(current, p),
                ],
              ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  List<Widget> _textControls(OverlayItem item, NaraPalette p) {
    return <Widget>[
      Text(
        'Text cover က ဒီဇိုင်း card ပါ — စာသား ရိုက်ရန် မလိုပါ။ ' +
            (item.introMs <= 0
                ? 'အမြဲ ပေါ်နေပါမယ်။'
                : 'ဗီဒီယို အစမှာ '
                    '${(item.introMs / 1000).toStringAsFixed(1)} စက္ကန့် ပြပါမယ်။'),
        style: TextStyle(fontSize: 10, height: 1.4, color: p.muted),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          _quickChip(p, 'Dark', () => controller.updateSelected(
                (OverlayItem current) => current.copyWith(
                  template: OverlayTemplate.square,
                  fillColor: 0xFF1E1E2E,
                ),
              )),
          _quickChip(p, 'Light', () => controller.updateSelected(
                (OverlayItem current) => current.copyWith(
                  template: OverlayTemplate.rounded,
                  fillColor: 0xFFF6F2FF,
                ),
              )),
          _quickChip(p, 'Purple', () => controller.updateSelected(
                (OverlayItem current) => current.copyWith(
                  template: OverlayTemplate.rounded,
                  fillColor: 0xFF5B21B6,
                ),
              )),
          _quickChip(p, 'Gradient', () => controller.updateSelected(
                (OverlayItem current) => current.copyWith(
                  template: OverlayTemplate.gradient,
                  gradientStart: 0xFF7C4DFF,
                  gradientEnd: 0xFF00BFA5,
                ),
              )),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final OverlayTemplate template in OverlayTemplate.values)
            _designCard(
              p: p,
              label: template.label,
              selected: item.template == template,
              onTap: () => controller.updateSelected(
                (OverlayItem current) => current.copyWith(template: template),
              ),
              child: _ShapePreview(
                template: template,
                fill: item.fillColor,
                gradientStart: item.gradientStart,
                gradientEnd: item.gradientEnd,
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      _slider(
        p,
        'Intro (sec)',
        item.introMs / 1000,
        0,
        6,
        (double value) => controller.updateSelected(
          (OverlayItem current) =>
              current.copyWith(introMs: (value * 1000).round()),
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
    ];
  }

  List<Widget> _logoControls(OverlayItem item, NaraPalette p) {
    return <Widget>[
      Text(
        'Logo Frame (${OverlayMask.values.length})',
        style: TextStyle(fontSize: 10, color: p.muted),
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final OverlayMask mask in OverlayMask.values)
            _designCard(
              p: p,
              label: mask.label,
              selected: item.mask == mask,
              onTap: () => controller.updateSelected(
                (OverlayItem current) => current.copyWith(mask: mask),
              ),
              child: _ShapePreview(mask: mask),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        children: <Widget>[
          OutlinedButton.icon(
            onPressed: () => controller.updateSelected(
              (OverlayItem current) => current.copyWith(x: 0.5, y: 0.5),
            ),
            icon: const PixelIcon(Icons.center_focus_strong_rounded, size: 14),
            label: const Text('Center', style: TextStyle(fontSize: 10)),
          ),
          OutlinedButton.icon(
            onPressed: () => controller.updateSelected(
              (OverlayItem current) => current.copyWith(
                mask: OverlayMask.square,
                rotation: 0,
                zoom: 1,
                flipH: false,
                flipV: false,
                borderWidth: 0,
                opacity: 1,
              ),
            ),
            icon: const PixelIcon(Icons.restart_alt_rounded, size: 14),
            label: const Text('Reset frame', style: TextStyle(fontSize: 10)),
          ),
        ],
      ),
      const SizedBox(height: 6),
      ..._imageControls(item, p),
    ];
  }

  List<Widget> _imageControls(OverlayItem item, NaraPalette p) {
    return <Widget>[
      Wrap(
        spacing: 6,
        children: <Widget>[
          ChoiceChip(
            label: const Text('Intro 2.5s', style: TextStyle(fontSize: 10)),
            selected: item.introMs > 0,
            onSelected: (_) => controller.updateSelected(
              (OverlayItem current) => current.copyWith(introMs: 2500),
            ),
          ),
          ChoiceChip(
            label: const Text('Always', style: TextStyle(fontSize: 10)),
            selected: item.introMs <= 0,
            onSelected: (_) => controller.updateSelected(
              (OverlayItem current) => current.copyWith(introMs: 0),
            ),
          ),
        ],
      ),
      if (item.introMs > 0) ...<Widget>[
        _slider(
          p,
          'Intro (sec)',
          item.introMs / 1000,
          0,
          6,
          (double value) => controller.updateSelected(
            (OverlayItem current) =>
                current.copyWith(introMs: (value * 1000).round()),
          ),
        ),
      ],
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
            icon: const PixelIcon(Icons.rotate_90_degrees_cw_rounded, size: 15),
            label: const Text('Rotate', style: TextStyle(fontSize: 10)),
          ),
          OutlinedButton.icon(
            onPressed: () => controller.updateSelected(
              (OverlayItem current) => current.copyWith(flipH: !current.flipH),
            ),
            icon: const PixelIcon(Icons.flip_rounded, size: 15),
            label: const Text('Flip H', style: TextStyle(fontSize: 10)),
          ),
          OutlinedButton.icon(
            onPressed: () => controller.updateSelected(
              (OverlayItem current) => current.copyWith(flipV: !current.flipV),
            ),
            icon: const PixelIcon(Icons.flip_camera_android_rounded, size: 15),
            label: const Text('Flip V', style: TextStyle(fontSize: 10)),
          ),
          OutlinedButton.icon(
            onPressed: () => controller.updateSelected(
              (OverlayItem current) => current.copyWith(zoom: 1, rotation: 0),
            ),
            icon: const PixelIcon(Icons.restart_alt_rounded, size: 15),
            label: const Text('Reset', style: TextStyle(fontSize: 10)),
          ),
          if (item.kind != OverlayKind.logo)
            OutlinedButton.icon(
              onPressed: () => controller.updateSelected(
                (OverlayItem current) => current.copyWith(
                  x: 0.5,
                  y: 0.5,
                  w: 1,
                  h: 1,
                  zoom: 1,
                  rotation: 0,
                ),
              ),
              icon: const PixelIcon(Icons.fit_screen_rounded, size: 15),
              label: const Text('Fit movie', style: TextStyle(fontSize: 10)),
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
    return SizedBox(
      height: 34,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 86,
            child:
                Text(label, style: TextStyle(fontSize: 10, color: p.muted)),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                onChangeStart: (_) => controller.beginGesture(),
                onChanged: onChanged,
                onChangeEnd: (_) => controller.endGesture(),
              ),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              value.toStringAsFixed(2),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 9, color: p.muted),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _assetMenu(
    BuildContext context,
    NaraPalette p,
    OverlayAsset asset,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.70),
      backgroundColor: p.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded),
              title: const Text('Replace image'),
              onTap: () {
                Navigator.of(sheet).pop();
                controller.replaceAsset(asset);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Delete'),
              onTap: () {
                Navigator.of(sheet).pop();
                controller.removeAsset(asset);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickChip(NaraPalette p, String label, VoidCallback onTap) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 28),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        textStyle: const TextStyle(fontSize: 10),
      ),
      child: Text(label),
    );
  }

  Widget _designCard({
    required NaraPalette p,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 96,
        padding: const EdgeInsets.fromLTRB(6, 7, 6, 6),
        decoration: BoxDecoration(
          color: selected ? p.goldSoft : p.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? p.teal : p.ink.withValues(alpha: 0.10),
            width: selected ? 1.6 : 1,
          ),
          boxShadow: selected
              ? <BoxShadow>[
                  BoxShadow(
                    color: p.teal.withValues(alpha: 0.18),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(height: 42, child: Center(child: child)),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? p.teal : p.muted,
                    ),
                  ),
                ),
                if (selected) ...<Widget>[
                  const SizedBox(width: 3),
                  Icon(Icons.check_circle_rounded, size: 11, color: p.teal),
                ],
              ],
            ),
          ],
        ),
      ),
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

/// Small visual preview for the template and logo cards.
class _ShapePreview extends StatelessWidget {
  const _ShapePreview({
    this.template,
    this.mask,
    this.fill,
    this.gradientStart,
    this.gradientEnd,
  });

  final OverlayTemplate? template;
  final OverlayMask? mask;
  final int? fill;
  final int? gradientStart;
  final int? gradientEnd;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(68, 40),
      painter: _ShapePreviewPainter(
        template: template,
        mask: mask,
        fill: fill,
        gradientStart: gradientStart,
        gradientEnd: gradientEnd,
      ),
    );
  }
}

class _ShapePreviewPainter extends CustomPainter {
  const _ShapePreviewPainter({
    this.template,
    this.mask,
    this.fill,
    this.gradientStart,
    this.gradientEnd,
  });

  final OverlayTemplate? template;
  final OverlayMask? mask;
  final int? fill;
  final int? gradientStart;
  final int? gradientEnd;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Rect.fromLTWH(2, 3, size.width - 4, size.height - 6);
    final OverlayTemplate? design = template;
    if (design != null) {
      final double radius = switch (design) {
        OverlayTemplate.pill => rect.height / 2,
        OverlayTemplate.square => 0,
        OverlayTemplate.rounded => 6,
        OverlayTemplate.gradient => 5,
        OverlayTemplate.glass => 5,
        OverlayTemplate.outline => 6,
        OverlayTemplate.neon => 6,
      };
      final Path path = Path()
        ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
      final Paint fill = Paint();
      if (design == OverlayTemplate.gradient) {
        fill.shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(gradientStart ?? 0xFF7C4DFF),
            Color(gradientEnd ?? 0xFF00BFA5),
          ],
        ).createShader(rect);
      } else if (design == OverlayTemplate.glass) {
        fill.color = Colors.white.withValues(alpha: 0.30);
      } else if (design == OverlayTemplate.outline) {
        fill.color = Colors.transparent;
      } else if (design == OverlayTemplate.neon) {
        fill.color = const Color(0xFF0B0B1A);
      } else {
        fill.color = Color(this.fill ?? 0xFF26263A);
      }
      if (design != OverlayTemplate.outline) canvas.drawPath(path, fill);
      if (design == OverlayTemplate.neon) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..color = const Color(0xFF00E5FF).withValues(alpha: 0.45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: 0.45),
      );
      return;
    }
    final OverlayMask? shape = mask;
    if (shape != null) {
      final Path path = _maskPath(shape, rect);
      canvas.drawPath(path, Paint()..color = const Color(0xFF00BFA5));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: 0.6),
      );
    }
  }

  Path _maskPath(OverlayMask shape, Rect r) {
    switch (shape) {
      case OverlayMask.circle:
        return Path()..addOval(r);
      case OverlayMask.rounded:
        return Path()
          ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)));
      case OverlayMask.square:
        return Path()..addRect(r);
      case OverlayMask.hexagon:
        final Path path = Path();
        for (int i = 0; i < 6; i++) {
          final double angle = -math.pi / 2 + i * math.pi / 3;
          final double x = r.center.dx + r.width / 2 * math.cos(angle);
          final double y = r.center.dy + r.height / 2 * math.sin(angle);
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        return path..close();
      case OverlayMask.heart:
        final double w = r.width;
        final double h = r.height;
        return Path()
          ..moveTo(r.center.dx, r.bottom)
          ..cubicTo(
            r.left - w * 0.12,
            r.top + h * 0.38,
            r.left + w * 0.22,
            r.top - h * 0.18,
            r.center.dx,
            r.top + h * 0.28,
          )
          ..cubicTo(
            r.right - w * 0.22,
            r.top - h * 0.18,
            r.right + w * 0.12,
            r.top + h * 0.38,
            r.center.dx,
            r.bottom,
          )
          ..close();
    }
  }

  @override
  bool shouldRepaint(covariant _ShapePreviewPainter old) =>
      old.template != template || old.mask != mask;
}
