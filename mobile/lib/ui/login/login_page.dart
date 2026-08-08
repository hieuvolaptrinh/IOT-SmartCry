import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/config/app_config.dart';
import '../../core/constant/app_colors.dart';
import '../../routes/routes.dart';
import '../../viewmodel/login/login_cubit.dart';
import '../../viewmodel/login/login_state.dart';
import '../shared/app_background.dart';
import '../shared/app_logo.dart';
import '../shared/primary_button.dart';
import 'widget/auth_text_field.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.successRoute = Routes.main});

  final String successRoute;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _userNameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;

  @override
  void dispose() {
    _userNameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return BlocConsumer<LoginCubit, LoginState>(
      listenWhen: (previous, current) =>
          previous.status != current.status &&
          current.status == LoginStatus.success,
      listener: (context, state) {
        Navigator.pushReplacementNamed(context, widget.successRoute);
      },
      builder: (context, state) {
        return Scaffold(
          body: AppBackground(
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 52,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 430),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const AppLogo(size: 72, showText: true),
                              const SizedBox(height: 24),
                              Text(
                                'Chào mừng trở lại',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.displaySmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Đăng nhập để tiếp tục hành trình tập trung và theo dõi tiến bộ mỗi ngày.',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyLarge
                                    ?.copyWith(
                                      color: colors.textSecondary,
                                      height: 1.5,
                                    ),
                              ),
                              const SizedBox(height: 30),
                              _LoginCard(
                                child: Form(
                                  key: _formKey,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      AuthTextField(
                                        key: const Key('login_username'),
                                        controller: _userNameController,
                                        label: 'Tên đăng nhập',
                                        hintText: 'Nhập tên đăng nhập',
                                        prefixIcon:
                                            Icons.person_outline_rounded,
                                        validator: _validateUserName,
                                        textInputAction: TextInputAction.next,
                                      ),
                                      const SizedBox(height: 16),
                                      AuthTextField(
                                        key: const Key('login_password'),
                                        controller: _passwordController,
                                        label: 'Mật khẩu',
                                        hintText: 'Nhập mật khẩu',
                                        prefixIcon: Icons.lock_outline_rounded,
                                        obscureText: _obscurePassword,
                                        validator: _validatePassword,
                                        textInputAction: TextInputAction.done,
                                        onFieldSubmitted: (_) => _submit(state),
                                        suffixIcon: IconButton(
                                          key: const Key(
                                            'toggle_password_visibility',
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              _obscurePassword =
                                                  !_obscurePassword;
                                            });
                                          },
                                          icon: Icon(
                                            _obscurePassword
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                          ),
                                        ),
                                      ),
                                      if (state.errorMessage != null) ...[
                                        const SizedBox(height: 16),
                                        _ErrorMessage(
                                          message: state.errorMessage!,
                                        ),
                                      ],
                                      if (AppConfig.authMode ==
                                          AuthMode.fake) ...[
                                        const SizedBox(height: 16),
                                        const _DemoCredentials(),
                                      ],
                                      const SizedBox(height: 20),
                                      PrimaryButton(
                                        text: 'Đăng nhập',
                                        isLoading: state.isLoading,
                                        onPressed: state.isLoading
                                            ? null
                                            : () => _submit(state),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  String? _validateUserName(String? value) {
    if ((value ?? '').trim().isEmpty) {
      return 'Vui lòng nhập tên đăng nhập';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) {
      return 'Vui lòng nhập mật khẩu';
    }
    if (password.length < 6) {
      return 'Mật khẩu tối thiểu 6 ký tự';
    }
    return null;
  }

  void _submit(LoginState state) {
    FocusScope.of(context).unfocus();
    if (state.isLoading || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    context.read<LoginCubit>().login(
      userName: _userNameController.text,
      password: _passwordController.text,
    );
  }
}

class _LoginCard extends StatelessWidget {
  const _LoginCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 32,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      key: const Key('login_error'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: colors.error,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _DemoCredentials extends StatelessWidget {
  const _DemoCredentials();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      key: const Key('demo_credentials'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.infoContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        'Tài khoản demo: demo / focusup123',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.info,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
