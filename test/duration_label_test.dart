import 'package:flutter_test/flutter_test.dart';
import 'package:nara_tts/core/utils/duration_label.dart';

void main() {
  test('whole minutes drop the seconds', () {
    expect(recapDurationLabel(120, myanmar: false), '2 min');
    expect(recapDurationLabel(180, myanmar: false), '3 min');
    expect(recapDurationLabel(300, myanmar: false), '5 min');
  });

  test('mixed lengths keep both parts', () {
    expect(recapDurationLabel(90, myanmar: false), '1 min 30 sec');
    expect(recapDurationLabel(45, myanmar: false), '45 sec');
  });

  test('Myanmar labels use မိနစ် and စက္ကန့်', () {
    expect(recapDurationLabel(120, myanmar: true), '2 မိနစ်');
    expect(recapDurationLabel(90, myanmar: true), '1 မိနစ် 30 စက္ကန့်');
  });

  test('negative input is clamped to zero', () {
    expect(recapDurationLabel(-5, myanmar: false), '0 sec');
  });
}
