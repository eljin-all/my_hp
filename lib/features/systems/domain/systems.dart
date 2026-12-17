import 'package:flutter/material.dart';

class SystemInfo {
  final String id;
  final String name;
  final String subtitle;
  final IconData icon;
  final Color accent;

  const SystemInfo({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.icon,
    required this.accent,
  });

  String get assetPath => 'assets/systems/$id';
  String get modelPath => '$assetPath/model.glb';
  String get previewPath => '$assetPath/preview.png';
}

const List<SystemInfo> allSystems = [
  SystemInfo(
    id: 'cardiovascular_system',
    name: 'Сердце и сосуды',
    subtitle: 'Сердечно-сосудистая система',
    icon: Icons.favorite_rounded,
    accent: Color(0xFFFF5C7A),
  ),
  SystemInfo(
    id: 'respiratory_system',
    name: 'Дыхание',
    subtitle: 'Дыхательная система',
    icon: Icons.air_rounded,
    accent: Color(0xFF54C6EB),
  ),
  SystemInfo(
    id: 'nervous_system',
    name: 'Нервная система',
    subtitle: 'Мозг и нервы',
    icon: Icons.psychology_rounded,
    accent: Color(0xFFB197FC),
  ),
  SystemInfo(
    id: 'digestive_system',
    name: 'Пищеварение',
    subtitle: 'ЖКТ и печень',
    icon: Icons.restaurant_rounded,
    accent: Color(0xFFFFB454),
  ),
  SystemInfo(
    id: 'endocrine_system',
    name: 'Гормоны',
    subtitle: 'Эндокринная система',
    icon: Icons.water_drop_rounded,
    accent: Color(0xFF63E6BE),
  ),
  SystemInfo(
    id: 'immune_system',
    name: 'Иммунитет',
    subtitle: 'Защитные силы организма',
    icon: Icons.shield_rounded,
    accent: Color(0xFF74C0FC),
  ),
  SystemInfo(
    id: 'infections',
    name: 'Инфекции',
    subtitle: 'Вирусы и бактерии',
    icon: Icons.coronavirus_rounded,
    accent: Color(0xFFE599F7),
  ),
  SystemInfo(
    id: 'musculoskeletal_system',
    name: 'Опорно-двигательная',
    subtitle: 'Кости, мышцы, суставы',
    icon: Icons.accessibility_new_rounded,
    accent: Color(0xFFFFA8A8),
  ),
  SystemInfo(
    id: 'oncology',
    name: 'Онкология',
    subtitle: 'Новообразования',
    icon: Icons.biotech_rounded,
    accent: Color(0xFFFF8787),
  ),
  SystemInfo(
    id: 'oral_cavity',
    name: 'Полость рта',
    subtitle: 'Зубы и слизистая',
    icon: Icons.sentiment_satisfied_alt_rounded,
    accent: Color(0xFFFFD43B),
  ),
  SystemInfo(
    id: 'vision_and_hearing',
    name: 'Зрение и слух',
    subtitle: 'Глаза и уши',
    icon: Icons.visibility_rounded,
    accent: Color(0xFF4DABF7),
  ),
  SystemInfo(
    id: 'skin',
    name: 'Кожа',
    subtitle: 'Кожные покровы',
    icon: Icons.spa_rounded,
    accent: Color(0xFFFFC078),
  ),
  SystemInfo(
    id: 'genitourinary_system_male',
    name: 'Мочеполовая',
    subtitle: 'Мужская мочеполовая система',
    icon: Icons.male_rounded,
    accent: Color(0xFF38D9A9),
  ),
  SystemInfo(
    id: 'genitourinary_system_female',
    name: 'Мочеполовая',
    subtitle: 'Женская мочеполовая система',
    icon: Icons.female_rounded,
    accent: Color(0xFFFF8FA3),
  ),
];

List<SystemInfo> systemsForGender(String gender) {
  return allSystems.where((system) {
    if (system.id.endsWith('_male')) return gender != 'female';
    if (system.id.endsWith('_female')) return gender == 'female';
    return true;
  }).toList();
}

SystemInfo? systemById(String id) {
  for (final system in allSystems) {
    if (system.id == id) return system;
  }
  return null;
}
