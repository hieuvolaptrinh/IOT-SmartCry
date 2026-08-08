import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../network/api_client.dart';
import '../../data/local/dao/user_dao.dart';
import '../../data/local/database/app_database.dart';
import '../../data/local/datasource/token_local_datasource.dart';
import '../../data/local/datasource/user_local_datasource.dart';
import '../../data/local/pref/preference_service.dart';

class CoreDependencies extends StatelessWidget {
  const CoreDependencies({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<PreferenceService>(
          create: (_) => const PreferenceService(),
        ),
        RepositoryProvider<TokenLocalDataSource>(
          create: (_) => TokenLocalDataSourceImpl(),
        ),
        RepositoryProvider<ApiClient>(
          create: (context) => ApiClient(
            tokenProvider: context.read<TokenLocalDataSource>().getAccessToken,
          ),
        ),
        RepositoryProvider<AppDatabase>(
          create: (_) => AppDatabase(),
          dispose: (database) => database.close(),
        ),
        RepositoryProvider<UserDao>(
          create: (context) => UserDao(context.read<AppDatabase>()),
        ),
        RepositoryProvider<UserLocalDataSource>(
          create: (context) => UserLocalDataSourceImpl(context.read<UserDao>()),
        ),
      ],
      child: child,
    );
  }
}
