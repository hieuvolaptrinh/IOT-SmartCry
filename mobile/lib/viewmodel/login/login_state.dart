import 'package:equatable/equatable.dart';

import '../../domain/entity/user_entity.dart';

enum LoginStatus { initial, loading, success, failure }

class LoginState extends Equatable {
  const LoginState({
    this.status = LoginStatus.initial,
    this.user,
    this.errorMessage,
  });

  final LoginStatus status;
  final UserEntity? user;
  final String? errorMessage;

  bool get isLoading => status == LoginStatus.loading;

  @override
  List<Object?> get props => [status, user, errorMessage];
}
