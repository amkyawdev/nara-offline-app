import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/features/tts/models/history_entry.dart';

void main() {
  test('migrates the legacy List<String> fixture', () {
    final List<HistoryEntry> entries = HistoryEntry.migrateLegacy(<String>[
      'first',
      '',
      'second',
    ]);
    expect(entries.map((HistoryEntry e) => e.text), <String>[
      'first',
      'second',
    ]);
    expect(entries.every((HistoryEntry e) => e.at == null), isTrue);
  });

  test('round-trips dated entries through JSON', () {
    final DateTime at = DateTime(2026, 12, 17, 9, 30);
    final HistoryEntry entry = HistoryEntry(text: 'hello', at: at);
    final HistoryEntry? back = HistoryEntry.fromJson(entry.toJson());
    expect(back?.text, 'hello');
    expect(back?.at, at);
  });

  test('reads a legacy string from JSON', () {
    expect(HistoryEntry.fromJson('old')?.text, 'old');
    expect(HistoryEntry.fromJson(<String, Object?>{'text': ''}), isNull);
  });
}
