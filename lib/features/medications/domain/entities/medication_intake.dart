class MedicationIntake {
  final int medicationId;
  final DateTime date;
  final int minutes;
  final DateTime takenAt;

  const MedicationIntake({
    required this.medicationId,
    required this.date,
    required this.minutes,
    required this.takenAt,
  });

  String get dateKey => MedicationIntake.formatDateKey(date);

  static String formatDateKey(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static DateTime? parseDateKey(String? value) {
    final raw = value?.trim();
    if (raw == null || raw.isEmpty) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }
}
