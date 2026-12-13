/// Compares dotted versions such as `2.0.6` or `2.0.6 (8)`.
List<int>? _parts(String value) {
  final RegExpMatch? match = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(value);
  if (match == null) return null;
  return <int>[
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  ];
}

/// True when [current] is the same as or newer than [target].
bool isVersionAtLeast(String current, String target) {
  final List<int>? have = _parts(current);
  final List<int>? need = _parts(target);
  if (have == null || need == null) return false;
  for (int i = 0; i < 3; i++) {
    if (have[i] != need[i]) return have[i] > need[i];
  }
  return true;
}
