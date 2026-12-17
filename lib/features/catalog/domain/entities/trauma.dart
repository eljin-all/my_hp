class Trauma {
  final int id;
  final String name;
  final int minusHp;
  final int scaleType;
  final String system;

  const Trauma({
    required this.id,
    required this.name,
    required this.minusHp,
    required this.scaleType,
    required this.system,
  });

  factory Trauma.fromDb(Map<String, Object?> row) {
    return Trauma(
      id: (row['id'] as num).toInt(),
      name: row['name'] as String? ?? '',
      minusHp: (row['minus_hp'] as num?)?.toInt() ?? 0,
      scaleType: (row['scale_type'] as num?)?.toInt() ?? 0,
      system: row['system'] as String? ?? '',
    );
  }

  factory Trauma.fromMap(Map<String, dynamic> map) {
    return Trauma(
      id: (map['id'] as num).toInt(),
      name: map['name'] as String? ?? '',
      minusHp: (map['minus_hp'] as num?)?.toInt() ?? 0,
      scaleType: (map['scale_type'] as num?)?.toInt() ?? 0,
      system: (map['system'] as String? ?? '').toLowerCase(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'minus_hp': minusHp,
        'scale_type': scaleType,
        'system': system,
      };
}
