import 'package:flutter/widgets.dart';

import 'auth_dependencies.dart';
import 'core_dependencies.dart';
import 'onboarding_dependencies.dart';

/// Composition root của ứng dụng.
///
/// Chỉ dependency dùng chung và có vòng đời toàn app được đặt tại đây.
/// UseCase và Cubit/ViewModel được tạo trong feature flow tương ứng.
class AppDependencies extends StatelessWidget {
  const AppDependencies({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CoreDependencies(
      child: AuthDependencies(child: OnboardingDependencies(child: child)),
    );
  }
}
