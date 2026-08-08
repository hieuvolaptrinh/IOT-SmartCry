import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/network/api_exceptions.dart';
import '../../domain/usecases/auth/login_usecase.dart';
import 'login_state.dart';

class LoginCubit extends Cubit<LoginState> {
  LoginCubit(this._loginUseCase) : super(const LoginState());

  final LoginUseCase _loginUseCase;

  Future<void> login({
    required String userName,
    required String password,
  }) async {
    if (state.isLoading) {
      return;
    }

    emit(const LoginState(status: LoginStatus.loading));
    try {
      final user = await _loginUseCase(
        userName: userName.trim(),
        password: password,
      );
      emit(LoginState(status: LoginStatus.success, user: user));
    } on ApiException catch (error) {
      emit(
        LoginState(status: LoginStatus.failure, errorMessage: error.message),
      );
    } catch (_) {
      emit(
        const LoginState(
          status: LoginStatus.failure,
          errorMessage: 'Đăng nhập không thành công. Vui lòng thử lại.',
        ),
      );
    }
  }
}
