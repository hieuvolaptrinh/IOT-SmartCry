import '../../../core/network/api_exceptions.dart';
import '../../model/auth_response_model.dart';
import '../../model/user_model.dart';
import 'auth_remote_datasource.dart';

/// Fake có chủ đích để dev chạy và đọc đủ luồng MVVM khi chưa có backend.
class FakeAuthRemoteDataSource implements AuthRemoteDataSource {
  const FakeAuthRemoteDataSource({
    this.delay = const Duration(milliseconds: 700),
  });

  static const demoUserName = 'demo';
  static const demoPassword = 'focusup123';

  final Duration delay;

  @override
  Future<AuthResponseModel> login({
    required String userName,
    required String password,
  }) async {
    await Future<void>.delayed(delay);

    if (userName.trim() != demoUserName || password != demoPassword) {
      throw const ApiException(
        message: 'Tên đăng nhập hoặc mật khẩu không đúng.',
        statusCode: 401,
      );
    }

    return const AuthResponseModel(
      accessToken: 'focusup-demo-access-token',
      user: UserModel(
        id: 'demo-user',
        userName: demoUserName,
        email: 'demo@focusup.app',
        fullName: 'FocusUp Demo',
        role: 'user',
      ),
    );
  }
}
