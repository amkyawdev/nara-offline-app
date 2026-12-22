import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/features/recap/widgets/motion_library_panel.dart';

void main() {
  test('motion library exposes the motion categories without text editing', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final MotionLibrary library = await MotionLibrary.load();
    expect(library.categories.length, 3);
    expect(library.categories.first.groups, isNotEmpty);
    expect(
      library.categories.map((MotionLibraryCategory c) => c.id),
      containsAll(<String>['cinema', 'camera', 'particles']),
    );
    expect(
      library.categories.map((MotionLibraryCategory c) => c.id),
      isNot(contains('text')),
    );
  });
}
