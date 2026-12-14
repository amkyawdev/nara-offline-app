/// State for the Image Overlay & Logo Editor.
///
/// The editor, the recap live preview and the native export all read the same
/// [OverlayItem] list, which is why preview and render agree.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:nara_tts/core/platform/platform_bridge.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/image_editor/services/overlay_store.dart';

class ImageEditorController extends ChangeNotifier {
  ImageEditorController({
    OverlayStore? store,
    PlatformBridge? bridge,
  })  : _store = store ?? OverlayStore(),
        _bridge = bridge ?? const PlatformBridge();

  final OverlayStore _store;
  final PlatformBridge _bridge;

  List<OverlayItem> overlays = const <OverlayItem>[];
  List<OverlayAsset> library = const <OverlayAsset>[];
  String? selectedId;
  bool loading = true;
  bool safeArea = true;
  bool snapEnabled = true;
  bool importing = false;
  String? notice;
  String? error;

  final List<List<OverlayItem>> _undo = <List<OverlayItem>>[];
  final List<List<OverlayItem>> _redo = <List<OverlayItem>>[];
  bool _gestureOpen = false;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get hasOverlays => overlays.isNotEmpty;
  int get selectedIndex => overlays.indexWhere((OverlayItem item) => item.id == selectedId);
  OverlayItem? get selected =>
      selectedIndex < 0 ? null : overlays[selectedIndex];

  List<Map<String, Object?>> get exportMaps =>
      overlays.map((OverlayItem item) => item.toMap()).toList(growable: false);

  Future<void> load() async {
    library = await _store.loadLibrary();
    final List<OverlayItem> saved = await _store.loadOverlays();
    overlays = saved
        .where((OverlayItem item) =>
            item.kind == OverlayKind.textBox || File(item.path).existsSync())
        .map(_repair)
        .toList(growable: false);
    loading = false;
    notifyListeners();
  }

  /// Older builds could save an item far outside the frame; pull it back in.
  OverlayItem _repair(OverlayItem item) {
    final double w = item.w.clamp(0.04, 1.0);
    final double h = item.h.clamp(0.03, 1.0);
    return item.copyWith(
      w: w,
      h: h,
      x: item.x.clamp(0.0, 1.0 - w),
      y: item.y.clamp(0.0, 1.0 - h),
    );
  }

  void toggleSafeArea() {
    safeArea = !safeArea;
    notifyListeners();
  }

  void toggleSnap() {
    snapEnabled = !snapEnabled;
    notifyListeners();
  }

  void select(String? id) {
    if (selectedId == id) return;
    selectedId = id;
    notifyListeners();
  }

  /// Imports PNG/JPG/WEBP files; the first one is placed on the frame.
  Future<bool> importImages({
    OverlayKind kind = OverlayKind.image,
    bool template = false,
  }) async {
    importing = true;
    error = null;
    notice = null;
    notifyListeners();
    try {
      final PickImagesResult result = await _bridge.pickImages().timeout(
            const Duration(minutes: 10),
            onTimeout: () => const PickImagesResult(
              images: <PickedImage>[],
              status: 'timeout',
            ),
          );
      final List<PickedImage> picked = result.images;
      if (picked.isEmpty) {
        notice = 'ပုံ မရပါ (${result.status})';
        return false;
      }
      final int stamp = DateTime.now().millisecondsSinceEpoch;
      final List<OverlayAsset> added = <OverlayAsset>[];
      for (int i = 0; i < picked.length; i++) {
        added.add(OverlayAsset(
          id: 'asset-$stamp-$i',
          name: picked[i].name,
          path: picked[i].path,
          kind: kind,
          addedAt: stamp + i,
        ));
      }
      library = <OverlayAsset>[...library, ...added];
      await _store.saveLibrary(library);
      if (added.isNotEmpty) addAsset(added.first, intro: template);
      notice = template
          ? 'Template ${added.length} ခု တင်ပြီး — အစမှာ ၂.၅ စက္ကန့် ပေါ်ပါမယ်'
          : kind == OverlayKind.logo
              ? 'Logo ${added.length} ခု တင်ပြီးပါပြီ'
              : 'Image ${added.length} ခု တင်ပြီးပါပြီ';
      return added.isNotEmpty;
    } on Object catch (exception) {
      error = 'Image တင်၍ မရပါ - $exception';
      return false;
    } finally {
      importing = false;
      notifyListeners();
    }
  }

  OverlayItem _textItem(OverlayTemplate template) {
    // A text cover is a design card, not a text field: it is shown for the
    // first seconds of the video to cover the source titles.
    final OverlayItem base = OverlayItem(
      id: _newId(),
      kind: OverlayKind.textBox,
      template: template,
      x: 0.10,
      y: 0.34,
      w: 0.80,
      h: 0.32,
      introMs: 2500,
    );
    switch (template) {
      case OverlayTemplate.rounded:
        return base.copyWith(corner: 0.18);
      case OverlayTemplate.square:
        return base.copyWith(corner: 0, fillColor: 0xF226263A);
      case OverlayTemplate.pill:
        return base.copyWith(
          corner: 0.5,
          h: 0.12,
          fillColor: 0xF20E3B3A,
        );
      case OverlayTemplate.gradient:
        return base.copyWith(corner: 0.22);
      case OverlayTemplate.glass:
        return base.copyWith(
          corner: 0.2,
          fillColor: 0x40FFFFFF,
          borderColor: 0x80FFFFFF,
          borderWidth: 0.002,
        );
      case OverlayTemplate.outline:
        return base.copyWith(
          corner: 0.18,
          fillColor: 0x00000000,
          borderColor: 0xFFFFFFFF,
          borderWidth: 0.007,
        );
      case OverlayTemplate.neon:
        return base.copyWith(
          corner: 0.22,
          fillColor: 0xCC0B0B1A,
          borderColor: 0xFF00E5FF,
          borderWidth: 0.007,
        );
    }
  }

  void addText(OverlayTemplate template) {
    _snapshot();
    final OverlayItem item = _textItem(template);
    overlays = <OverlayItem>[...overlays, item];
    selectedId = item.id;
    _persist();
    notifyListeners();
  }

  void addAsset(OverlayAsset asset, {bool intro = false}) {
    _snapshot();
    final bool logo = asset.kind == OverlayKind.logo;
    final OverlayItem item = OverlayItem(
      id: _newId(),
      kind: logo ? OverlayKind.logo : OverlayKind.image,
      path: asset.path,
      // A template covers the whole frame so it matches the movie ratio.
      x: intro ? 0.5 : (logo ? 0.06 : 0.22),
      y: intro ? 0.5 : (logo ? 0.06 : 0.30),
      w: intro ? 1.0 : (logo ? 0.18 : 0.40),
      h: intro ? 1.0 : (logo ? 0.18 : 0.28),
      mask: intro ? OverlayMask.square : OverlayMask.rounded,
      corner: intro ? 0 : (logo ? 0.5 : 0.08),
      shadowBlur: logo ? 0.008 : 0,
      shadowDy: 0.006,
      introMs: intro ? 2500 : 0,
    );
    overlays = <OverlayItem>[...overlays, item];
    selectedId = item.id;
    _persist();
    notifyListeners();
  }

  /// Call on gesture start so a whole drag is a single undo step.
  void beginGesture() {
    if (_gestureOpen) return;
    _snapshot();
    _gestureOpen = true;
  }

  void endGesture() {
    if (!_gestureOpen) return;
    _gestureOpen = false;
    _persist();
  }

  void updateSelected(OverlayItem Function(OverlayItem item) change) {
    final int index = selectedIndex;
    if (index < 0) return;
    if (!_gestureOpen) _snapshot();
    final List<OverlayItem> next = List<OverlayItem>.of(overlays);
    next[index] = change(next[index]);
    overlays = next;
    if (!_gestureOpen) _persist();
    notifyListeners();
  }

  void updateById(String id, OverlayItem Function(OverlayItem item) change) {
    final int index = overlays.indexWhere((OverlayItem item) => item.id == id);
    if (index < 0) return;
    if (!_gestureOpen) _snapshot();
    final List<OverlayItem> next = List<OverlayItem>.of(overlays);
    next[index] = change(next[index]);
    overlays = next;
    if (!_gestureOpen) _persist();
    notifyListeners();
  }

  void deleteSelected() {
    final int index = selectedIndex;
    if (index < 0) return;
    _snapshot();
    final List<OverlayItem> next = List<OverlayItem>.of(overlays)..removeAt(index);
    overlays = next;
    selectedId = next.isEmpty ? null : next[index.clamp(0, next.length - 1)].id;
    _persist();
    notifyListeners();
  }

  void duplicateSelected() {
    final OverlayItem? item = selected;
    if (item == null) return;
    _snapshot();
    final OverlayItem copy = item.copyWith(
      id: _newId(),
      x: (item.x + 0.03).clamp(0.0, 0.95),
      y: (item.y + 0.03).clamp(0.0, 0.95),
    );
    overlays = <OverlayItem>[...overlays, copy];
    selectedId = copy.id;
    _persist();
    notifyListeners();
  }

  void toggleLock() {
    final OverlayItem? item = selected;
    if (item == null) return;
    updateSelected((OverlayItem value) => value.copyWith(locked: !value.locked));
  }

  void snapSelected() {
    final OverlayItem? item = selected;
    if (item == null) return;
    updateSelected((OverlayItem value) => value.copyWith(
          x: (1 - value.w) / 2,
          y: (1 - value.h) / 2,
        ));
  }

  void bringForward() => _reorder(1);
  void sendBackward() => _reorder(-1);

  void bringToFront() {
    final int index = selectedIndex;
    if (index < 0 || index == overlays.length - 1) return;
    _snapshot();
    final List<OverlayItem> next = List<OverlayItem>.of(overlays);
    next.add(next.removeAt(index));
    overlays = next;
    _persist();
    notifyListeners();
  }

  void sendToBack() {
    final int index = selectedIndex;
    if (index <= 0) return;
    _snapshot();
    final List<OverlayItem> next = List<OverlayItem>.of(overlays);
    next.insert(0, next.removeAt(index));
    overlays = next;
    _persist();
    notifyListeners();
  }

  void _reorder(int direction) {
    final int index = selectedIndex;
    final int target = index + direction;
    if (index < 0 || target < 0 || target >= overlays.length) return;
    _snapshot();
    final List<OverlayItem> next = List<OverlayItem>.of(overlays);
    final OverlayItem item = next.removeAt(index);
    next.insert(target, item);
    overlays = next;
    _persist();
    notifyListeners();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(List<OverlayItem>.of(overlays));
    overlays = _undo.removeLast();
    if (!overlays.any((OverlayItem item) => item.id == selectedId)) {
      selectedId = overlays.isEmpty ? null : overlays.last.id;
    }
    _persist();
    notifyListeners();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(List<OverlayItem>.of(overlays));
    overlays = _redo.removeLast();
    if (!overlays.any((OverlayItem item) => item.id == selectedId)) {
      selectedId = overlays.isEmpty ? null : overlays.last.id;
    }
    _persist();
    notifyListeners();
  }

  void clearAll() {
    if (overlays.isEmpty) return;
    _snapshot();
    overlays = const <OverlayItem>[];
    selectedId = null;
    _persist();
    notifyListeners();
  }

  Future<void> removeAsset(OverlayAsset asset) async {
    library = library.where((OverlayAsset item) => item.id != asset.id).toList(growable: false);
    overlays = overlays
        .where((OverlayItem item) => item.path != asset.path)
        .toList(growable: false);
    if (!overlays.any((OverlayItem item) => item.id == selectedId)) {
      selectedId = null;
    }
    await _store.deleteAsset(asset);
    await _store.saveLibrary(library);
    _persist();
    notifyListeners();
  }

  /// Replaces the selected image/logo with a new upload.
  Future<void> updateSelectedImage() async {
    if (selected == null) return;
    final PickImagesResult result = await _bridge.pickImages();
    final List<PickedImage> picked = result.images;
    if (picked.isEmpty) {
      notice = 'ပုံ မရပါ (${result.status})';
      notifyListeners();
      return;
    }
    final String path = picked.first.path;
    updateSelected((OverlayItem item) => item.copyWith(path: path));
    library = <OverlayAsset>[
      ...library,
      OverlayAsset(
        id: 'asset-${DateTime.now().millisecondsSinceEpoch}',
        name: picked.first.name,
        path: path,
        kind: selected?.kind ?? OverlayKind.image,
        addedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    ];
    await _store.saveLibrary(library);
    notice = 'Image အသစ် ပြောင်းပြီးပါပြီ';
    notifyListeners();
  }

  /// Replaces a library file, updating every overlay that uses it.
  Future<void> replaceAsset(OverlayAsset asset) async {
    final PickImagesResult result = await _bridge.pickImages();
    final List<PickedImage> picked = result.images;
    if (picked.isEmpty) {
      notice = 'ပုံ မရပါ (${result.status})';
      notifyListeners();
      return;
    }
    final String oldPath = asset.path;
    final String newPath = picked.first.path;
    library = library
        .map((OverlayAsset item) => item.id == asset.id
            ? OverlayAsset(
                id: item.id,
                name: picked.first.name,
                path: newPath,
                kind: item.kind,
                addedAt: item.addedAt,
              )
            : item)
        .toList(growable: false);
    overlays = overlays
        .map((OverlayItem item) =>
            item.path == oldPath ? item.copyWith(path: newPath) : item)
        .toList(growable: false);
    await _store.deleteAsset(asset);
    await _store.saveLibrary(library);
    _persist();
    notice = 'Image ပြောင်းပြီးပါပြီ';
    notifyListeners();
  }

  void _snapshot() {
    _undo.add(List<OverlayItem>.of(overlays));
    if (_undo.length > 40) _undo.removeAt(0);
    _redo.clear();
  }

  void _persist() {
    unawaited(_store.saveOverlays(overlays).catchError((Object _) {}));
  }

  String _newId() =>
      'ov-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
}
