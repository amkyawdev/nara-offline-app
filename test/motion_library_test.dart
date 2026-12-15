import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/features/recap/widgets/motion_library_panel.dart';

void main() {
  test('motion library exposes four SVG categories', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final MotionLibrary library = await MotionLibrary.load();
    expect(library.categories.length, 4);
    expect(library.categories.first.groups, isNotEmpty);
    expect(
      library.categories.map((MotionLibraryCategory c) => c.id),
      containsAll(<String>['text', 'cinema', 'camera', 'particles']),
    );
  });
}
