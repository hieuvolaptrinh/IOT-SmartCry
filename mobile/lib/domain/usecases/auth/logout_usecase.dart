import '../../repository/auth_repository.dart';

/// Use case đăng xuất.
///
/// Repository sẽ quyết định cần xóa user local, token, cache hay gọi API logout.
class LogoutUseCase {
  const LogoutUseCase(this._repository);

  final AuthRepository _repository;

  Future<void> call() {
    return _repository.logout();
  }
}
