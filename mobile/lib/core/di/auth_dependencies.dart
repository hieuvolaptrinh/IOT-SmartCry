import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../config/app_config.dart';
import '../network/api_client.dart';
import '../../data/local/datasource/token_local_datasource.dart';
import '../../data/local/datasource/user_local_datasource.dart';
import '../../data/remote/auth/auth_remote_datasource.dart';
import '../../data/remote/auth/auth_remote_datasource_impl.dart';
import '../../data/remote/auth/fake_auth_remote_datasource.dart';
import '../../data/repository/auth_repository_impl.dart';
import '../../domain/repository/auth_repository.dart';

class AuthDependencies extends StatelessWidget {
  const AuthDependencies({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRemoteDataSource>(
          create: (context) {
            return switch (AppConfig.authMode) {
              AuthMode.fake => const FakeAuthRemoteDataSource(),
              AuthMode.remote => AuthRemoteDataSourceImpl(
                context.read<ApiClient>(),
              ),
            };
          },
        ),
        RepositoryProvider<AuthRepository>(
          create: (context) => AuthRepositoryImpl(
            remoteDataSource: context.read<AuthRemoteDataSource>(),
            tokenLocalDataSource: context.read<TokenLocalDataSource>(),
            userLocalDataSource: context.read<UserLocalDataSource>(),
          ),
        ),
      ],
      child: child,
    );
  }
}
