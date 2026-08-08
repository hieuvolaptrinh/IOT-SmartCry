import '../../entity/user_entity.dart';
import '../../repository/auth_repository.dart';

/// Use case lấy user đã lưu ở local.
///
/// Màn splash/home/profile không đọc Drift trực tiếp, mà đi qua use case để
/// giữ UI tách khỏi chi tiết lưu trữ local.
class GetCurrentUserUseCase {
  const GetCurrentUserUseCase(this._repository);

  final AuthRepository _repository;

  Future<UserEntity?> call() {
    return _repository.getCurrentUser();
  }
}
