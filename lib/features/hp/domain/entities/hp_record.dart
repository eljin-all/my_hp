class HpRecord {
  final int hp;
  final DateTime time;

  const HpRecord({required this.hp, required this.time});

  factory HpRecord.fromDb(Map<String, Object?> row) {
    return HpRecord(
      hp: (row['hp'] as num?)?.toInt() ?? 0,
      time: DateTime.tryParse(row['time'] as String? ?? '') ?? DateTime(0),
    );
  }

  Map<String, dynamic> toJson() => {
        'hp': hp,
        'time': time.toIso8601String(),
      };
}
