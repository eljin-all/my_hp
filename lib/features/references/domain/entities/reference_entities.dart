class FoodItem {
  final int id;
  final String name;
  final String category;
  final double kcal;
  final double protein;
  final double fat;
  final double carbs;
  final String note;

  const FoodItem({
    required this.id,
    required this.name,
    required this.category,
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
    this.note = '',
  });

  factory FoodItem.fromDb(Map<String, Object?> row) {
    return FoodItem(
      id: (row['id'] as num?)?.toInt() ?? 0,
      name: row['name'] as String? ?? '',
      category: row['category'] as String? ?? '',
      kcal: (row['kcal'] as num?)?.toDouble() ?? 0,
      protein: (row['protein'] as num?)?.toDouble() ?? 0,
      fat: (row['fat'] as num?)?.toDouble() ?? 0,
      carbs: (row['carbs'] as num?)?.toDouble() ?? 0,
      note: row['note'] as String? ?? '',
    );
  }
}

class ReferenceEntry {
  final int id;
  final String name;
  final String category;
  final String description;
  final String details;
  final String note;

  const ReferenceEntry({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    this.details = '',
    this.note = '',
  });

  factory ReferenceEntry.fromDb(Map<String, Object?> row) {
    return ReferenceEntry(
      id: (row['id'] as num?)?.toInt() ?? 0,
      name: row['name'] as String? ?? '',
      category: row['category'] as String? ?? '',
      description: row['description'] as String? ?? '',
      details: row['details'] as String? ?? '',
      note: row['note'] as String? ?? '',
    );
  }
}

enum ReferenceSection {
  habits,
  skin,
  dental,
  labs,
  vaccinations,
  doctorVisits,
}
