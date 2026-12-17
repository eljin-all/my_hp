import 'package:sqflite/sqflite.dart';

import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';

class ProfileRepository {
  ProfileRepository(this._database);

  final AppDatabase _database;

  Future<UserModel?> getUser() async {
    final db = await _database.database;
    final rows = await db.query(
      'profile',
      where: 'id = 1',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return UserModel(
      name: row['name'] as String? ?? 'Друг',
      age: (row['age'] as num?)?.toInt() ?? 30,
      height: (row['height'] as num?)?.toDouble() ?? 170,
      weight: (row['weight'] as num?)?.toDouble() ?? 65,
      gender: row['gender'] as String? ?? 'male',
    );
  }

  Future<void> saveUser(UserModel user) async {
    final db = await _database.database;
    final existing = await db.query(
      'profile',
      columns: ['avatar'],
      where: 'id = 1',
      limit: 1,
    );
    final avatar = existing.isEmpty ? null : existing.first['avatar'];
    await db.insert(
      'profile',
      {
        'id': 1,
        'name': user.name,
        'age': user.age,
        'height': user.height,
        'weight': user.weight,
        'gender': user.gender,
        'avatar': avatar,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> getAvatar() async {
    final db = await _database.database;
    final rows = await db.query(
      'profile',
      columns: ['avatar'],
      where: 'id = 1',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['avatar'] as String?;
  }

  Future<void> saveAvatar(String? base64Image) async {
    final db = await _database.database;
    final value = (base64Image == null || base64Image.isEmpty)
        ? null
        : base64Image;
    await db.update(
      'profile',
      {'avatar': value},
      where: 'id = 1',
    );
  }
}
