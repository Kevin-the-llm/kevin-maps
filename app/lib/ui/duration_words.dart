/// Says how long something takes, like "18 min" or "2 h 45".
String durationText(Duration duration) {
  final minutes = (duration.inSeconds / 60).ceil();
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final minutesLeft = minutes % 60;
  return minutesLeft == 0 ? '$hours h' : '$hours h $minutesLeft';
}
