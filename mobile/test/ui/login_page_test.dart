import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:focus_up/core/network/api_exceptions.dart';
import 'package:focus_up/domain/entity/user_entity.dart';
import 'package:focus_up/domain/usecases/auth/login_usecase.dart';
import 'package:focus_up/ui/login/login_page.dart';
import 'package:focus_up/viewmodel/login/login_cubit.dart';

class _MockLoginUseCase extends Mock implements LoginUseCase {}

void main() {
  late _MockLoginUseCase useCase;
  late LoginCubit cubit;

  setUp(() {
    useCase = _MockLoginUseCase();
    cubit = LoginCubit(useCase);
  });

  tearDown(() => cubit.close());

  Widget app() {
    return BlocProvider.value(
      value: cubit,
      child: MaterialApp(
        home: const LoginPage(successRoute: '/success'),
        routes: {
          '/success': (_) => const Scaffold(body: Text('LOGIN_SUCCESS')),
        },
      ),
    );
  }

  Finder field(String key) {
    return find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byType(TextFormField),
    );
  }

  Finder editableField(String key) {
    return find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byType(EditableText),
    );
  }

  testWidgets('validates username and password', (tester) async {
    await tester.pumpWidget(app());

    await tester.tap(find.text('Đăng nhập'));
    await tester.pump();

    expect(find.text('Vui lòng nhập tên đăng nhập'), findsOneWidget);
    expect(find.text('Vui lòng nhập mật khẩu'), findsOneWidget);
    verifyNever(
      () => useCase(
        userName: any(named: 'userName'),
        password: any(named: 'password'),
      ),
    );
  });

  testWidgets('toggles password visibility', (tester) async {
    await tester.pumpWidget(app());

    expect(
      tester.widget<EditableText>(editableField('login_password')).obscureText,
      isTrue,
    );

    await tester.tap(find.byKey(const Key('toggle_password_visibility')));
    await tester.pump();

    expect(
      tester.widget<EditableText>(editableField('login_password')).obscureText,
      isFalse,
    );
  });

  testWidgets('shows loading and repository error', (tester) async {
    final completer = Completer<UserEntity>();
    when(
      () => useCase(userName: 'demo', password: 'wrong-password'),
    ).thenAnswer((_) => completer.future);

    await tester.pumpWidget(app());
    await tester.enterText(field('login_username'), 'demo');
    await tester.enterText(field('login_password'), 'wrong-password');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.completeError(
      const ApiException(message: 'Tên đăng nhập hoặc mật khẩu không đúng.'),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_error')), findsOneWidget);
    expect(
      find.text('Tên đăng nhập hoặc mật khẩu không đúng.'),
      findsOneWidget,
    );
  });

  testWidgets('navigates only after successful login', (tester) async {
    when(() => useCase(userName: 'demo', password: 'focusup123')).thenAnswer(
      (_) async => const UserEntity(
        id: 'demo-user',
        userName: 'demo',
        fullName: 'FocusUp Demo',
      ),
    );

    await tester.pumpWidget(app());
    await tester.enterText(field('login_username'), 'demo');
    await tester.enterText(field('login_password'), 'focusup123');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();

    expect(find.text('LOGIN_SUCCESS'), findsOneWidget);
  });
}
