/// Human labels for the recap target length.
///
/// The UI works in whole minutes (2, 3, 5) while the controller stores
/// seconds, so the summary line needs the mixed form for prompt presets.
library;

String recapDurationLabel(int seconds, {required bool myanmar}) {
  final int total = seconds < 0 ? 0 : seconds;
  final int minutes = total ~/ 60;
  final int rest = total % 60;
  final String minuteWord = myanmar ? 'မိနစ်' : 'min';
  final String secondWord = myanmar ? 'စက္ကန့်' : 'sec';
  if (minutes == 0) return '$rest $secondWord';
  if (rest == 0) return '$minutes $minuteWord';
  return '$minutes $minuteWord $rest $secondWord';
}
