class Activity {
  final int id;
  final String name;
  final int hp;

  const Activity({
    required this.id,
    required this.name,
    required this.hp,
  });

  factory Activity.fromDb(Map<String, Object?> row) {
    return Activity(
      id: (row['id'] as num).toInt(),
      name: row['name'] as String? ?? '',
      hp: (row['hp'] as num?)?.toInt() ?? 0,
    );
  }

  factory Activity.fromMap(Map<String, dynamic> map) {
    return Activity(
      id: (map['id'] as num).toInt(),
      name: map['name'] as String? ?? '',
      hp: ((map['plus_hp'] ?? map['hp']) as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'hp': hp,
      };
}
