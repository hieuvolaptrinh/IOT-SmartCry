import '../../core/network/api_exceptions.dart';
import '../../domain/entity/user_entity.dart';
import '../../domain/repository/auth_repository.dart';
import '../local/datasource/token_local_datasource.dart';
import '../local/datasource/user_local_datasource.dart';
import '../remote/auth/auth_remote_datasource.dart';

class AuthRepositoryImpl implements AuthRepository {
  const AuthRepositoryImpl({
    required AuthRemoteDataSource remoteDataSource,
    required TokenLocalDataSource tokenLocalDataSource,
    required UserLocalDataSource userLocalDataSource,
  }) : _remoteDataSource = remoteDataSource,
       _tokenLocalDataSource = tokenLocalDataSource,
       _userLocalDataSource = userLocalDataSource;

  final AuthRemoteDataSource _remoteDataSource;
  final TokenLocalDataSource _tokenLocalDataSource;
  final UserLocalDataSource _userLocalDataSource;

  @override
  Future<UserEntity> login({
    required String userName,
    required String password,
  }) async {
    final response = await _remoteDataSource.login(
      userName: userName,
      password: password,
    );

    if (response.accessToken.isEmpty || response.user.id.isEmpty) {
      throw const ApiException(
        message: 'Dữ liệu phiên đăng nhập không hợp lệ.',
      );
    }

    await _tokenLocalDataSource.saveAccessToken(response.accessToken);
    try {
      await _userLocalDataSource.saveUser(response.user.toLocalEntity());
    } catch (_) {
      await _tokenLocalDataSource.clearAccessToken();
      rethrow;
    }

    return response.user.toEntity();
  }

  @override
  Future<UserEntity?> getCurrentUser() async {
    final token = await _tokenLocalDataSource.getAccessToken();
    if (token == null || token.isEmpty) {
      return null;
    }

    final user = await _userLocalDataSource.getUser();
    return user?.toEntity();
  }

  @override
  Future<void> logout() async {
    Object? firstError;
    StackTrace? firstStackTrace;

    try {
      await _tokenLocalDataSource.clearAccessToken();
    } catch (error, stackTrace) {
      firstError = error;
      firstStackTrace = stackTrace;
    }

    try {
      await _userLocalDataSource.clearUser();
    } catch (error, stackTrace) {
      firstError ??= error;
      firstStackTrace ??= stackTrace;
    }

    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace!);
    }
  }
}
