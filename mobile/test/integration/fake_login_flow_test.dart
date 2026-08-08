import 'package:flutter_test/flutter_test.dart';
import 'package:focus_up/data/local/datasource/token_local_datasource.dart';
import 'package:focus_up/data/local/datasource/user_local_datasource.dart';
import 'package:focus_up/data/local/entity/user_local_entity.dart';
import 'package:focus_up/data/remote/auth/fake_auth_remote_datasource.dart';
import 'package:focus_up/data/repository/auth_repository_impl.dart';
import 'package:focus_up/domain/usecases/auth/login_usecase.dart';
import 'package:focus_up/viewmodel/login/login_cubit.dart';
import 'package:focus_up/viewmodel/login/login_state.dart';

class _MemoryTokenLocal implements TokenLocalDataSource {
  String? token;

  @override
  Future<void> clearAccessToken() async => token = null;

  @override
  Future<String?> getAccessToken() async => token;

  @override
  Future<void> saveAccessToken(String value) async => token = value;
}

class _MemoryUserLocal implements UserLocalDataSource {
  UserLocalEntity? user;

  @override
  Future<void> clearUser() async => user = null;

  @override
  Future<UserLocalEntity?> getUser() async => user;

  @override
  Future<void> saveUser(UserLocalEntity value) async => user = value;
}

void main() {
  test('fake datasource runs the complete login vertical slice', () async {
    final tokenLocal = _MemoryTokenLocal();
    final userLocal = _MemoryUserLocal();
    final repository = AuthRepositoryImpl(
      remoteDataSource: const FakeAuthRemoteDataSource(delay: Duration.zero),
      tokenLocalDataSource: tokenLocal,
      userLocalDataSource: userLocal,
    );
    final cubit = LoginCubit(LoginUseCase(repository));

    await cubit.login(userName: 'demo', password: 'focusup123');

    expect(cubit.state.status, LoginStatus.success);
    expect(cubit.state.user?.userName, 'demo');
    expect(tokenLocal.token, 'focusup-demo-access-token');
    expect(userLocal.user?.id, 'demo-user');

    await cubit.close();
  });
}
