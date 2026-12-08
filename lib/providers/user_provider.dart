import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user_model.dart';
import '../services/user_service.dart';

final userNotifierProvider =
    AsyncNotifierProvider<UserNotifier, UserModel?>(UserNotifier.new);

final avatarProvider = FutureProvider<String?>((ref) {
  return UserService.getAvatar();
});

class UserNotifier extends AsyncNotifier<UserModel?> {
  @override
  Future<UserModel?> build() => UserService.getUser();

  Future<void> saveUser(UserModel user) async {
    await UserService.saveUser(user);
    state = AsyncValue.data(user);
  }

  Future<void> updateName(String name) async {
    final user = state.valueOrNull;
    if (user == null) return;
    await saveUser(user.copyWith(name: name));
  }
}
