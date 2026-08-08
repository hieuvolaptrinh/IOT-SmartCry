import '../entity/user_entity.dart';

abstract interface class AuthRepository {
  Future<UserEntity> login({
    required String userName,
    required String password,
  });

  Future<UserEntity?> getCurrentUser();

  Future<void> logout();
}
