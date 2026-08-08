import 'environment.dart';

/// Cấu hình chạy toàn app.
///
/// File này là nơi gom các biến phụ thuộc môi trường như baseUrl,
/// timeout, bật/tắt log network... UI, datasource, repository chỉ nên đọc
/// config từ đây thay vì hard-code trực tiếp trong nhiều file.
class AppConfig {
  AppConfig._();

  /// Môi trường hiện tại.
  ///
  /// Có thể truyền khi build:
  /// `flutter run --dart-define=APP_ENV=staging`
  static final AppEnvironment environment = AppEnvironmentX.fromValue(
    const String.fromEnvironment('APP_ENV', defaultValue: 'dev'),
  );

  /// Config chi tiết theo môi trường.
  static final EnvironmentConfig current =
      EnvironmentConfig.fromEnvironment(environment).copyWith(
        // Cho phép override baseUrl mà không cần sửa source code.
        // Ví dụ: flutter run --dart-define=API_BASE_URL=https://api.example.com
        baseUrl: const String.fromEnvironment('API_BASE_URL'),
      );

  static String get appName => current.appName;
  static String get baseUrl => current.baseUrl;
  static Duration get connectTimeout => current.connectTimeout;
  static Duration get receiveTimeout => current.receiveTimeout;
  static bool get enableNetworkLog => current.enableNetworkLog;
  static String get databaseName => current.databaseName;

  /// Chọn datasource auth bằng:
  /// `--dart-define=AUTH_MODE=fake|remote`.
  ///
  /// Dev dùng fake mặc định để base chạy độc lập với backend. Staging và
  /// production luôn dùng remote nếu không có override.
  static AuthMode get authMode {
    const override = String.fromEnvironment('AUTH_MODE');
    if (override.trim().toLowerCase() == 'fake') {
      return AuthMode.fake;
    }
    if (override.trim().toLowerCase() == 'remote') {
      return AuthMode.remote;
    }
    return environment == AppEnvironment.dev ? AuthMode.fake : AuthMode.remote;
  }
}

enum AuthMode { fake, remote }
