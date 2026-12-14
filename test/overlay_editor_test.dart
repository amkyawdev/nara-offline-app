import 'package:flutter_test/flutter_test.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/image_editor/services/overlay_store.dart';
import 'package:nara_tts/features/image_editor/widgets/overlay_painter.dart';
import 'package:material_ui/material_ui.dart';

ImageEditorController controller() =>
    ImageEditorController(store: OverlayStore());

void main() {
  group('OverlayItem', () {
    test('round-trips through JSON with every field intact', () {
      const OverlayItem item = OverlayItem(
        id: 'ov-1',
        kind: OverlayKind.logo,
        path: '/tmp/logo.png',
        text: 'hello',
        template: OverlayTemplate.glass,
        mask: OverlayMask.heart,
        x: 0.1,
        y: 0.2,
        w: 0.3,
        h: 0.4,
        rotation: 45,
        opacity: 0.6,
        corner: 0.3,
        fillColor: 0x80112233,
        borderColor: 0xFF445566,
        borderWidth: 0.004,
        shadowColor: 0xFF000000,
        shadowBlur: 0.01,
        shadowDx: 0.002,
        shadowDy: 0.003,
        shadowOpacity: 0.5,
        locked: true,
        aspectLock: false,
        align: 'right',
        textSize: 0.05,
        textColor: 0xFFFFFFFF,
        bold: false,
        fit: 'contain',
        zoom: 1.5,
        flipH: true,
        flipV: true,
        gradientStart: 0xFF111111,
        gradientEnd: 0xFF222222,
      );
      final OverlayItem copy =
          OverlayItem.fromMap(Map<Object?, Object?>.from(item.toMap()));
      expect(copy.toMap(), item.toMap());
    });

    test('unknown values fall back to the defaults', () {
      final OverlayItem item = OverlayItem.fromMap(<Object?, Object?>{
        'kind': 'mystery',
        'template': 'mystery',
        'mask': 'mystery',
      });
      expect(item.kind, OverlayKind.textBox);
      expect(item.template, OverlayTemplate.rounded);
      expect(item.mask, OverlayMask.rounded);
      expect(item.w, 0.4);
    });
  });

  group('geometry helpers', () {
    test('rectOf maps normalised values to pixels', () {
      const OverlayItem item = OverlayItem(
        id: 'a',
        kind: OverlayKind.image,
        x: 0.25,
        y: 0.5,
        w: 0.5,
        h: 0.25,
      );
      final Rect rect = OverlayPainter.rectOf(item, const Size(400, 200));
      expect(rect, const Rect.fromLTWH(100, 100, 200, 50));
    });

    test('rotatePoint turns around the centre', () {
      const Offset centre = Offset(10, 10);
      final Offset rotated = OverlayPainter.rotatePoint(
        const Offset(20, 10),
        centre,
        90,
      );
      expect(rotated.dx, closeTo(10, 0.001));
      expect(rotated.dy, closeTo(20, 0.001));
    });
  });

  group('ImageEditorController', () {
    test('adding a text cover selects it and records undo', () {
      final ImageEditorController c = controller();
      expect(c.canUndo, isFalse);
      c.addText(OverlayTemplate.pill);
      expect(c.overlays.length, 1);
      expect(c.selected, isNotNull);
      expect(c.selected!.template, OverlayTemplate.pill);
      expect(c.canUndo, isTrue);
      c.undo();
      expect(c.overlays, isEmpty);
      c.redo();
      expect(c.overlays.length, 1);
    });

    test('duplicate, lock and z-order keep the list consistent', () {
      final ImageEditorController c = controller();
      c.addText(OverlayTemplate.rounded);
      c.addText(OverlayTemplate.glass);
      final String second = c.overlays.last.id;
      c.duplicateSelected();
      expect(c.overlays.length, 3);
      expect(c.selected!.id, isNot(second));
      c.toggleLock();
      expect(c.selected!.locked, isTrue);
      c.sendBackward();
      expect(c.overlays.last.locked, isFalse);
      c.bringToFront();
      expect(c.overlays.last.locked, isTrue);
    });

    test('snap centres the selected item', () {
      final ImageEditorController c = controller();
      c.addText(OverlayTemplate.square);
      c.snapSelected();
      final OverlayItem item = c.selected!;
      expect(item.x, closeTo((1 - item.w) / 2, 0.0001));
      expect(item.y, closeTo((1 - item.h) / 2, 0.0001));
    });

    test('exportMaps matches the native field names', () {
      final ImageEditorController c = controller();
      c.addText(OverlayTemplate.gradient);
      final Map<String, Object?> map = c.exportMaps.single;
      for (final String key in <String>[
        'id',
        'kind',
        'x',
        'y',
        'w',
        'h',
        'rotation',
        'opacity',
        'template',
        'gradientStart',
        'gradientEnd',
      ]) {
        expect(map.containsKey(key), isTrue, reason: key);
      }
    });
  });
}
