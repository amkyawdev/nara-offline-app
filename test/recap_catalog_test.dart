import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/features/recap/models/recap_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('recap catalog loads the Zero ONNX prompts and effects', () async {
    final List<RecapPrompt> prompts = await RecapCatalog.prompts();
    final List<RecapEffect> effects = await RecapCatalog.effects();

    expect(prompts.length, 10);
    expect(prompts.first.visualEffects, isNotEmpty);
    expect(effects.length, greaterThanOrEqualTo(10));
    expect(effects.where((RecapEffect e) => e.available), isNotEmpty);
  });

  test('every recap font asset is declared', () {
    expect(recapFonts.map((RecapFontOption f) => f.asset), contains(
      'assets/fonts/NotoSansMyanmar.ttf',
    ));
    expect(recapResolutions.length, 2);
  });
}
