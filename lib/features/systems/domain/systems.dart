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
    accent: Color(0xFFB85A5A),
  ),
  SystemInfo(
    id: 'respiratory_system',
    name: 'Дыхание',
    subtitle: 'Дыхательная система',
    icon: Icons.air_rounded,
    accent: Color(0xFFB37B63),
  ),
  SystemInfo(
    id: 'nervous_system',
    name: 'Нервная система',
    subtitle: 'Мозг и нервы',
    icon: Icons.psychology_rounded,
    accent: Color(0xFFA96B6B),
  ),
  SystemInfo(
    id: 'digestive_system',
    name: 'Пищеварение',
    subtitle: 'ЖКТ и печень',
    icon: Icons.restaurant_rounded,
    accent: Color(0xFFB07A5E),
  ),
  SystemInfo(
    id: 'endocrine_system',
    name: 'Гормоны',
    subtitle: 'Эндокринная система',
    icon: Icons.water_drop_rounded,
    accent: Color(0xFFBF7474),
  ),
  SystemInfo(
    id: 'immune_system',
    name: 'Иммунитет',
    subtitle: 'Защитные силы организма',
    icon: Icons.shield_rounded,
    accent: Color(0xFF9E6C62),
  ),
  SystemInfo(
    id: 'infections',
    name: 'Инфекции',
    subtitle: 'Вирусы и бактерии',
    icon: Icons.coronavirus_rounded,
    accent: Color(0xFFC08A8A),
  ),
  SystemInfo(
    id: 'musculoskeletal_system',
    name: 'Опорно-двигательная',
    subtitle: 'Кости, мышцы, суставы',
    icon: Icons.accessibility_new_rounded,
    accent: Color(0xFFAE7566),
  ),
  SystemInfo(
    id: 'oncology',
    name: 'Онкология',
    subtitle: 'Новообразования',
    icon: Icons.biotech_rounded,
    accent: Color(0xFF9C4848),
  ),
  SystemInfo(
    id: 'oral_cavity',
    name: 'Полость рта',
    subtitle: 'Зубы и слизистая',
    icon: Icons.sentiment_satisfied_alt_rounded,
    accent: Color(0xFFB88972),
  ),
  SystemInfo(
    id: 'vision_and_hearing',
    name: 'Зрение и слух',
    subtitle: 'Глаза и уши',
    icon: Icons.visibility_rounded,
    accent: Color(0xFFA67A6C),
  ),
  SystemInfo(
    id: 'skin',
    name: 'Кожа',
    subtitle: 'Кожные покровы',
    icon: Icons.spa_rounded,
    accent: Color(0xFFC2917E),
  ),
  SystemInfo(
    id: 'genitourinary_system_male',
    name: 'Мочеполовая',
    subtitle: 'Мужская мочеполовая система',
    icon: Icons.male_rounded,
    accent: Color(0xFFB16D62),
  ),
  SystemInfo(
    id: 'genitourinary_system_female',
    name: 'Мочеполовая',
    subtitle: 'Женская мочеполовая система',
    icon: Icons.female_rounded,
    accent: Color(0xFFC27E7E),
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
