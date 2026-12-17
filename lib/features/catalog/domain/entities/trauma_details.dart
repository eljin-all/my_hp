class TraumaDetails {
  final double param;
  final DateTime? startedAt;
  final int? durationDays;

  const TraumaDetails({
    required this.param,
    this.startedAt,
    this.durationDays,
  });

  String? get startedAtLabel {
    final date = startedAt;
    if (date == null) return null;
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day.$month.${date.year}';
  }

  String? get trackingLabel {
    final parts = <String>[];
    if (startedAt != null) parts.add('с ${startedAtLabel!}');
    if (durationDays != null && durationDays! > 0) {
      parts.add('$durationDays дн.');
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }
}
