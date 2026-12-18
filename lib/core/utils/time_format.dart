/// Форматирует минуты от полуночи как ЧЧ:ММ.
String formatMinutesOfDay(int minutes) {
  final clamped = minutes.clamp(0, 1439);
  final hour = clamped ~/ 60;
  final minute = clamped % 60;
  return '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';
}
