import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/repository/auth_repository.dart';
import '../../domain/usecases/auth/login_usecase.dart';
import '../../viewmodel/login/login_cubit.dart';
import 'login_page.dart';

/// Feature composition:
/// LoginUseCase -> LoginCubit (ViewModel) -> LoginPage (UI).
class LoginFlow extends StatelessWidget {
  const LoginFlow({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          LoginCubit(LoginUseCase(context.read<AuthRepository>())),
      child: const LoginPage(),
    );
  }
}
