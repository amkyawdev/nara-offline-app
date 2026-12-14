import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/image_editor/services/overlay_store.dart';
import 'package:nara_tts/features/image_editor/widgets/overlay_canvas.dart';

void main() {
  testWidgets('dragging moves the item by a normalised amount',
      (WidgetTester tester) async {
    final ImageEditorController controller =
        ImageEditorController(store: OverlayStore());
    controller.addText(OverlayTemplate.rounded);
    final OverlayItem start = controller.selected!;

    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 180,
            child: OverlayCanvas(
              controller: controller,
              interactive: true,
              showHandles: true,
              positionMs: -1,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final Offset origin = tester.getTopLeft(find.byType(OverlayCanvas));
    final Offset centre = origin +
        Offset(
          (start.x + start.w / 2) * 320,
          (start.y + start.h / 2) * 180,
        );
    await tester.dragFrom(centre, const Offset(32, 18));
    // Let the double-tap recogniser's timer expire.
    await tester.pump(const Duration(milliseconds: 500));

    final OverlayItem moved = controller.selected!;
    // ignore: avoid_print
    print('start=(${start.x}, ${start.y}) moved=(${moved.x}, ${moved.y})');
    expect(moved.x, greaterThan(start.x));
    expect(moved.y, greaterThan(start.y));
    // A pixel delta would move it by ~32, far past 1.0.
    expect(moved.x, lessThan(start.x + 0.3));
    expect(moved.y, lessThan(start.y + 0.3));
    expect(moved.x + moved.w, lessThanOrEqualTo(1.0001));
  });
}
