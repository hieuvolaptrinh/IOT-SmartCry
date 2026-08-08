import '../../entity/user_entity.dart';
import '../../repository/auth_repository.dart';

class LoginUseCase {
  const LoginUseCase(this._repository);

  final AuthRepository _repository;

  Future<UserEntity> call({
    required String userName,
    required String password,
  }) {
    return _repository.login(userName: userName, password: password);
  }
}
