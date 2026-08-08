import 'package:equatable/equatable.dart';

enum OnboardingStatus { loading, ready, saving, completed, failure }

class OnboardingState extends Equatable {
  const OnboardingState({
    this.status = OnboardingStatus.loading,
    this.pageIndex = 0,
    this.hasLoaded = false,
    this.errorMessage,
  });

  final OnboardingStatus status;
  final int pageIndex;

  /// Phân biệt lỗi đọc preference với lỗi lưu sau khi UI đã sẵn sàng.
  final bool hasLoaded;
  final String? errorMessage;

  @override
  List<Object?> get props => [status, pageIndex, hasLoaded, errorMessage];
}
