import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_up/core/di/app_dependencies.dart';
import 'package:focus_up/core/network/api_client.dart';
import 'package:focus_up/data/local/dao/user_dao.dart';
import 'package:focus_up/data/local/database/app_database.dart';
import 'package:focus_up/data/local/datasource/token_local_datasource.dart';
import 'package:focus_up/data/local/datasource/user_local_datasource.dart';
import 'package:focus_up/data/local/pref/preference_service.dart';
import 'package:focus_up/domain/repository/auth_repository.dart';
import 'package:focus_up/domain/repository/onboarding_repository.dart';

void main() {
  testWidgets(
    'composition root exposes shared infrastructure and repositories',
    (tester) async {
      var verified = false;

      await tester.pumpWidget(
        AppDependencies(
          child: Builder(
            builder: (context) {
              expect(context.read<PreferenceService>(), isNotNull);
              expect(context.read<TokenLocalDataSource>(), isNotNull);
              expect(context.read<ApiClient>(), isNotNull);
              expect(context.read<AppDatabase>(), isNotNull);
              expect(context.read<UserDao>(), isNotNull);
              expect(context.read<UserLocalDataSource>(), isNotNull);
              expect(context.read<AuthRepository>(), isNotNull);
              expect(context.read<OnboardingRepository>(), isNotNull);
              verified = true;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(verified, isTrue);
    },
  );
}
