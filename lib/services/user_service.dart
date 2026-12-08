import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_model.dart';

class UserService {
  static const _keyUser = 'user_profile';
  static const _keyAvatar = 'user_avatar';
  static const _keyThemeMode = 'theme_mode';
  static const _keyAge = 'age';
  static const _keyHeight = 'height';
  static const _keyWeight = 'weight';
  static const _keyGender = 'gender';
  static const _keyCurrentHp = 'current_hp';
  static const _keyDiseases = 'user_diseases';
  static const _keyTraumas = 'user_traumas';
  static const _keyActivities = 'user_activities';
  static const _keyDiseaseParams = 'disease_params';
  static const _keyTraumaParams = 'trauma_params';
  static const _keyActivityParams = 'activity_params';
  static const _keyHpHistory = 'hp_history';
  static const _keyReviveBonus = 'revive_bonus';

  // ---------- Профиль ----------

  static Future<void> saveUser(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUser, jsonEncode(user.toJson()));
    // Старые ключи оставляем для миграции и совместимости.
    await prefs.setInt(_keyAge, user.age);
    await prefs.setDouble(_keyHeight, user.height);
    await prefs.setDouble(_keyWeight, user.weight);
    await prefs.setString(_keyGender, user.gender);
  }

  static Future<UserModel?> getUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyUser);
    if (raw != null) {
      try {
        return UserModel.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        // Ниже попробуем прочитать старый формат.
      }
    }

    final age = prefs.getInt(_keyAge);
    final height = prefs.getDouble(_keyHeight);
    final weight = prefs.getDouble(_keyWeight);
    final gender = prefs.getString(_keyGender) ?? 'male';
    if (age == null || height == null || weight == null) return null;

    final user = UserModel(
      age: age,
      height: height,
      weight: weight,
      gender: gender,
    );
    await saveUser(user);
    return user;
  }

  static Future<void> saveAvatar(String? base64Image) async {
    final prefs = await SharedPreferences.getInstance();
    if (base64Image == null || base64Image.isEmpty) {
      await prefs.remove(_keyAvatar);
    } else {
      await prefs.setString(_keyAvatar, base64Image);
    }
  }

  static Future<String?> getAvatar() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAvatar);
  }

  static Future<void> saveThemeMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyThemeMode, mode);
  }

  static Future<String> getThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyThemeMode) ?? 'system';
  }

  // ---------- Выбранные записи ----------

  static Future<void> saveDiseases(List<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyDiseases, ids);
  }

  static Future<List<String>> getDiseases() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_keyDiseases) ?? [];
  }

  static Future<void> saveTraumas(List<int> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyTraumas, ids.map((e) => e.toString()).toList());
  }

  static Future<List<int>> getTraumas() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyTraumas) ?? [];
    return list.map((e) => int.tryParse(e) ?? 0).where((e) => e > 0).toList();
  }

  static Future<void> saveActivities(List<int> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _keyActivities,
      ids.map((e) => e.toString()).toList(),
    );
  }

  static Future<List<int>> getActivities() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyActivities) ?? [];
    return list.map((e) => int.tryParse(e) ?? 0).where((e) => e > 0).toList();
  }

  // ---------- Параметры записей ----------

  static Future<void> saveDiseaseParam(String diseaseId, double value) async {
    final prefs = await SharedPreferences.getInstance();
    final map = prefs.getString(_keyDiseaseParams);
    final data = map == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(map) as Map);
    data[diseaseId] = value;
    await prefs.setString(_keyDiseaseParams, jsonEncode(data));
  }

  static Future<double?> getDiseaseParam(String diseaseId) async {
    final prefs = await SharedPreferences.getInstance();
    final map = prefs.getString(_keyDiseaseParams);
    if (map == null) return null;
    final data = jsonDecode(map) as Map<String, dynamic>;
    return (data[diseaseId] as num?)?.toDouble();
  }

  static Future<void> removeDiseaseParam(String diseaseId) async {
    final prefs = await SharedPreferences.getInstance();
    final map = prefs.getString(_keyDiseaseParams);
    if (map == null) return;
    final data = Map<String, dynamic>.from(jsonDecode(map) as Map);
    data.remove(diseaseId);
    await prefs.setString(_keyDiseaseParams, jsonEncode(data));
  }

  static Future<void> saveTraumaParam(int id, double value) async {
    final prefs = await SharedPreferences.getInstance();
    final map = prefs.getString(_keyTraumaParams);
    final data = map == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(map) as Map);
    data[id.toString()] = value;
    await prefs.setString(_keyTraumaParams, jsonEncode(data));
  }

  static Future<double?> getTraumaParam(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final map = prefs.getString(_keyTraumaParams);
    if (map == null) return null;
    final data = jsonDecode(map) as Map<String, dynamic>;
    return (data[id.toString()] as num?)?.toDouble();
  }

  static Future<void> removeTraumaParam(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final map = prefs.getString(_keyTraumaParams);
    if (map == null) return;
    final data = Map<String, dynamic>.from(jsonDecode(map) as Map);
    data.remove(id.toString());
    await prefs.setString(_keyTraumaParams, jsonEncode(data));
  }

  static Future<void> saveActivityParam(int id, double value) async {
    final prefs = await SharedPreferences.getInstance();
    final map = prefs.getString(_keyActivityParams);
    final data = map == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(map) as Map);
    data[id.toString()] = value;
    await prefs.setString(_keyActivityParams, jsonEncode(data));
  }

  static Future<double?> getActivityParam(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final map = prefs.getString(_keyActivityParams);
    if (map == null) return null;
    final data = jsonDecode(map) as Map<String, dynamic>;
    return (data[id.toString()] as num?)?.toDouble();
  }

  static Future<void> removeActivityParam(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final map = prefs.getString(_keyActivityParams);
    if (map == null) return;
    final data = Map<String, dynamic>.from(jsonDecode(map) as Map);
    data.remove(id.toString());
    await prefs.setString(_keyActivityParams, jsonEncode(data));
  }

  // ---------- История HP ----------

  static Future<void> addHpRecord(int hp) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyHpHistory);
    final data = raw == null ? <Map<String, dynamic>>[] : _decodeHistory(raw);
    final now = DateTime.now();

    if (data.isNotEmpty && data.last['hp'] == hp) {
      // Не плодим одинаковые точки, если HP не менялся.
      return;
    }

    data.add({'hp': hp, 'time': now.toIso8601String()});
    if (data.length > 1000) {
      data.removeRange(0, data.length - 1000);
    }
    await prefs.setString(_keyHpHistory, jsonEncode(data));
  }

  static Future<List<Map<String, dynamic>>> getHpHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyHpHistory);
    if (raw == null) return [];
    final data = _decodeHistory(raw);
    data.sort((a, b) {
      final at = DateTime.tryParse(a['time'] as String? ?? '');
      final bt = DateTime.tryParse(b['time'] as String? ?? '');
      return (at ?? DateTime(0)).compareTo(bt ?? DateTime(0));
    });
    return data;
  }

  static List<Map<String, dynamic>> _decodeHistory(String raw) {
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) => e['hp'] is num)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveCurrentHp(int hp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyCurrentHp, hp);
  }

  // ---------- Бонус восстановления ----------

  static Future<void> saveReviveBonus(int bonus, {Duration? duration}) async {
    final prefs = await SharedPreferences.getInstance();
    final until = DateTime.now().add(duration ?? const Duration(hours: 24));
    await prefs.setString(
      _keyReviveBonus,
      jsonEncode({'bonus': bonus, 'until': until.toIso8601String()}),
    );
  }

  static Future<int> getReviveBonus() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyReviveBonus);
    if (raw == null) return 0;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final until = DateTime.tryParse(data['until'] as String? ?? '');
      if (until == null || until.isBefore(DateTime.now())) {
        await prefs.remove(_keyReviveBonus);
        return 0;
      }
      return (data['bonus'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> clearReviveBonus() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyReviveBonus);
  }

  // ---------- Сброс ----------

  static Future<void> clearHealthData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyDiseases);
    await prefs.remove(_keyTraumas);
    await prefs.remove(_keyActivities);
    await prefs.remove(_keyDiseaseParams);
    await prefs.remove(_keyTraumaParams);
    await prefs.remove(_keyActivityParams);
    await prefs.remove(_keyHpHistory);
    await prefs.remove(_keyReviveBonus);
  }
}
