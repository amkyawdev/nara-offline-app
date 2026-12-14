import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/image_editor/widgets/overlay_painter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('painter draws a text cover', () async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    OverlayPainter(
      items: <OverlayItem>[
        const OverlayItem(
          id: 'a',
          kind: OverlayKind.textBox,
          template: OverlayTemplate.neon,
        ),
      ],
      images: <String, ui.Image>{},
    ).paint(canvas, const Size(320, 180));
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(320, 180);
    final ByteData? data =
        await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    int painted = 0;
    for (int i = 3; i < data!.lengthInBytes; i += 4) {
      if (data.getUint8(i) > 0) painted++;
    }
    // ignore: avoid_print
    print('painted pixels: $painted');
    expect(painted, greaterThan(1000));
  });
}
