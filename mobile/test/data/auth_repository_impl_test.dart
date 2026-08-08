import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:focus_up/data/local/datasource/token_local_datasource.dart';
import 'package:focus_up/data/local/datasource/user_local_datasource.dart';
import 'package:focus_up/data/local/entity/user_local_entity.dart';
import 'package:focus_up/data/model/auth_response_model.dart';
import 'package:focus_up/data/model/user_model.dart';
import 'package:focus_up/data/remote/auth/auth_remote_datasource.dart';
import 'package:focus_up/data/repository/auth_repository_impl.dart';

class _MockRemote extends Mock implements AuthRemoteDataSource {}

class _MockTokenLocal extends Mock implements TokenLocalDataSource {}

class _MockUserLocal extends Mock implements UserLocalDataSource {}

void main() {
  late _MockRemote remote;
  late _MockTokenLocal tokenLocal;
  late _MockUserLocal userLocal;
  late AuthRepositoryImpl repository;

  const response = AuthResponseModel(
    accessToken: 'token',
    user: UserModel(id: 'user-1', userName: 'demo', fullName: 'Demo User'),
  );

  setUpAll(() {
    registerFallbackValue(const UserLocalEntity(id: '', fullName: ''));
  });

  setUp(() {
    remote = _MockRemote();
    tokenLocal = _MockTokenLocal();
    userLocal = _MockUserLocal();
    repository = AuthRepositoryImpl(
      remoteDataSource: remote,
      tokenLocalDataSource: tokenLocal,
      userLocalDataSource: userLocal,
    );
  });

  test('login stores token and user before returning entity', () async {
    when(
      () => remote.login(userName: 'demo', password: 'focusup123'),
    ).thenAnswer((_) async => response);
    when(() => tokenLocal.saveAccessToken('token')).thenAnswer((_) async {});
    when(() => userLocal.saveUser(any())).thenAnswer((_) async {});

    final user = await repository.login(
      userName: 'demo',
      password: 'focusup123',
    );

    expect(user.id, 'user-1');
    verifyInOrder([
      () => tokenLocal.saveAccessToken('token'),
      () => userLocal.saveUser(any()),
    ]);
  });

  test('login rolls token back when caching user fails', () async {
    when(
      () => remote.login(userName: 'demo', password: 'focusup123'),
    ).thenAnswer((_) async => response);
    when(() => tokenLocal.saveAccessToken('token')).thenAnswer((_) async {});
    when(() => userLocal.saveUser(any())).thenThrow(StateError('db error'));
    when(() => tokenLocal.clearAccessToken()).thenAnswer((_) async {});

    await expectLater(
      repository.login(userName: 'demo', password: 'focusup123'),
      throwsStateError,
    );

    verify(() => tokenLocal.clearAccessToken()).called(1);
  });

  test('remote login failure does not write local session', () async {
    when(
      () => remote.login(userName: 'demo', password: 'wrong-password'),
    ).thenThrow(StateError('remote error'));

    await expectLater(
      repository.login(userName: 'demo', password: 'wrong-password'),
      throwsStateError,
    );

    verifyNever(() => tokenLocal.saveAccessToken(any()));
    verifyNever(() => userLocal.saveUser(any()));
  });

  test('getCurrentUser does not read cache without a token', () async {
    when(() => tokenLocal.getAccessToken()).thenAnswer((_) async => null);

    expect(await repository.getCurrentUser(), isNull);
    verifyNever(() => userLocal.getUser());
  });

  test('getCurrentUser returns cached user with a valid token', () async {
    when(() => tokenLocal.getAccessToken()).thenAnswer((_) async => 'token');
    when(() => userLocal.getUser()).thenAnswer(
      (_) async => const UserLocalEntity(
        id: 'user-1',
        userName: 'demo',
        fullName: 'Demo User',
      ),
    );

    final user = await repository.getCurrentUser();

    expect(user?.id, 'user-1');
    expect(user?.userName, 'demo');
  });

  test('logout attempts to clear both stores', () async {
    when(
      () => tokenLocal.clearAccessToken(),
    ).thenThrow(StateError('secure storage error'));
    when(() => userLocal.clearUser()).thenAnswer((_) async {});

    await expectLater(repository.logout(), throwsStateError);

    verify(() => tokenLocal.clearAccessToken()).called(1);
    verify(() => userLocal.clearUser()).called(1);
  });
}
