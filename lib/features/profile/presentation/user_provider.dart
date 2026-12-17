import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';

final userNotifierProvider =
    AsyncNotifierProvider<UserNotifier, UserModel?>(UserNotifier.new);

final avatarProvider = FutureProvider<String?>((ref) {
  return ref.watch(profileRepositoryProvider).getAvatar();
});

class UserNotifier extends AsyncNotifier<UserModel?> {
  @override
  Future<UserModel?> build() => ref.read(profileRepositoryProvider).getUser();

  Future<void> saveUser(UserModel user) async {
    await ref.read(profileRepositoryProvider).saveUser(user);
    state = AsyncValue.data(user);
  }

  Future<void> updateName(String name) async {
    final user = state.valueOrNull;
    if (user == null) return;
    await saveUser(user.copyWith(name: name));
  }
}
