/// Cheap script hint for subtitle text.
///
/// The app has no language-detection model on device, so the UI only reports
/// which script dominates the cues: Burmese, Latin, or something else.
String detectLanguageHint(Iterable<String> texts) {
  var myanmar = 0;
  var latin = 0;
  var other = 0;
  for (final String text in texts) {
    for (final int rune in text.runes) {
      if (rune >= 0x1000 && rune <= 0x109F) {
        myanmar++;
      } else if ((rune >= 0x41 && rune <= 0x5A) ||
          (rune >= 0x61 && rune <= 0x7A)) {
        latin++;
      } else if (rune > 0x7F) {
        other++;
      }
    }
  }
  final int total = myanmar + latin + other;
  if (total == 0) return 'unknown';
  if (myanmar * 2 >= total) return 'my';
  if (latin * 2 >= total) return 'en';
  return 'other';
}
