class EmergencySettings {
  final bool enabled;
  final String phone;
  final int threshold;

  const EmergencySettings({
    required this.enabled,
    required this.phone,
    required this.threshold,
  });

  static const defaults = EmergencySettings(
    enabled: false,
    phone: '',
    threshold: 30,
  );

  EmergencySettings copyWith({
    bool? enabled,
    String? phone,
    int? threshold,
  }) {
    return EmergencySettings(
      enabled: enabled ?? this.enabled,
      phone: phone ?? this.phone,
      threshold: threshold ?? this.threshold,
    );
  }
}
