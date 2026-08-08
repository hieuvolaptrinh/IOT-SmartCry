import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:focus_up/core/network/api_exceptions.dart';
import 'package:focus_up/domain/entity/user_entity.dart';
import 'package:focus_up/domain/usecases/auth/login_usecase.dart';
import 'package:focus_up/viewmodel/login/login_cubit.dart';
import 'package:focus_up/viewmodel/login/login_state.dart';

class _MockLoginUseCase extends Mock implements LoginUseCase {}

void main() {
  late _MockLoginUseCase useCase;
  late LoginCubit cubit;

  const user = UserEntity(
    id: 'user-1',
    userName: 'demo',
    fullName: 'Demo User',
  );

  setUp(() {
    useCase = _MockLoginUseCase();
    cubit = LoginCubit(useCase);
  });

  tearDown(() => cubit.close());

  test('emits loading then success', () async {
    when(
      () => useCase(userName: 'demo', password: 'focusup123'),
    ).thenAnswer((_) async => user);

    final expectation = expectLater(
      cubit.stream,
      emitsInOrder([
        const LoginState(status: LoginStatus.loading),
        const LoginState(status: LoginStatus.success, user: user),
      ]),
    );

    await cubit.login(userName: ' demo ', password: 'focusup123');
    await expectation;
  });

  test('emits friendly failure from ApiException', () async {
    when(
      () => useCase(userName: 'demo', password: 'wrong-password'),
    ).thenThrow(const ApiException(message: 'Sai thông tin'));

    await cubit.login(userName: 'demo', password: 'wrong-password');

    expect(cubit.state.status, LoginStatus.failure);
    expect(cubit.state.errorMessage, 'Sai thông tin');
  });

  test('ignores a duplicate submit while loading', () async {
    final completer = Completer<UserEntity>();
    when(
      () => useCase(userName: 'demo', password: 'focusup123'),
    ).thenAnswer((_) => completer.future);

    final first = cubit.login(userName: 'demo', password: 'focusup123');
    await Future<void>.delayed(Duration.zero);
    await cubit.login(userName: 'demo', password: 'focusup123');
    completer.complete(user);
    await first;

    verify(() => useCase(userName: 'demo', password: 'focusup123')).called(1);
  });
}
