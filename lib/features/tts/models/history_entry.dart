/// One Studio history row. [at] is null for entries migrated from the old
/// `List<String>` storage, which had no timestamp.
class HistoryEntry {
  const HistoryEntry({required this.text, this.at});

  final String text;
  final DateTime? at;

  Map<String, Object?> toJson() => <String, Object?>{
    'text': text,
    if (at != null) 'at': at!.toIso8601String(),
  };

  static HistoryEntry? fromJson(Object? value) {
    if (value is String) return HistoryEntry(text: value);
    if (value is Map) {
      final Object? text = value['text'];
      if (text is! String || text.isEmpty) return null;
      final Object? at = value['at'];
      return HistoryEntry(
        text: text,
        at: at is String ? DateTime.tryParse(at) : null,
      );
    }
    return null;
  }

  /// Migrates the legacy `List<String>` format; entries keep no date.
  static List<HistoryEntry> migrateLegacy(Iterable<String> legacy) {
    return legacy
        .where((String text) => text.trim().isNotEmpty)
        .map((String text) => HistoryEntry(text: text))
        .toList(growable: false);
  }
}
