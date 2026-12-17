class Disease {
  final String id;
  final String name;
  final int hp;
  final String system;

  const Disease({
    required this.id,
    required this.name,
    required this.hp,
    required this.system,
  });

  factory Disease.fromDb(Map<String, Object?> row) {
    return Disease(
      id: row['id'] as String? ?? '',
      name: row['name'] as String? ?? '',
      hp: (row['hp'] as num?)?.toInt() ?? 0,
      system: row['system'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'hp': hp,
        'system': system,
      };
}
