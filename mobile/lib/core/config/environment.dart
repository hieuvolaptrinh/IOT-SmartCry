/// Các môi trường app thường dùng.
enum AppEnvironment { dev, staging, production }

extension AppEnvironmentX on AppEnvironment {
  static AppEnvironment fromValue(String value) {
    switch (value.trim().toLowerCase()) {
      case 'prod':
      case 'production':
        return AppEnvironment.production;
      case 'stg':
      case 'stage':
      case 'staging':
        return AppEnvironment.staging;
      case 'dev':
      case 'development':
      default:
        return AppEnvironment.dev;
    }
  }

  bool get isProduction => this == AppEnvironment.production;

  String get name {
    switch (this) {
      case AppEnvironment.dev:
        return 'dev';
      case AppEnvironment.staging:
        return 'staging';
      case AppEnvironment.production:
        return 'production';
    }
  }
}

/// Cấu hình cụ thể cho từng môi trường.
class EnvironmentConfig {
  const EnvironmentConfig({
    required this.appName,
    required this.baseUrl,
    required this.databaseName,
    required this.connectTimeout,
    required this.receiveTimeout,
    required this.enableNetworkLog,
  });

  final String appName;
  final String baseUrl;
  final String databaseName;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final bool enableNetworkLog;

  factory EnvironmentConfig.fromEnvironment(AppEnvironment environment) {
    switch (environment) {
      case AppEnvironment.dev:
        return const EnvironmentConfig(
          appName: 'FocusUp Dev',
          baseUrl: 'https://dev-api.example.com',
          databaseName: 'focus_up_dev.sqlite',
          connectTimeout: Duration(seconds: 30),
          receiveTimeout: Duration(seconds: 30),
          enableNetworkLog: true,
        );
      case AppEnvironment.staging:
        return const EnvironmentConfig(
          appName: 'FocusUp Staging',
          baseUrl: 'https://staging-api.example.com',
          databaseName: 'focus_up_staging.sqlite',
          connectTimeout: Duration(seconds: 30),
          receiveTimeout: Duration(seconds: 30),
          enableNetworkLog: true,
        );
      case AppEnvironment.production:
        return const EnvironmentConfig(
          appName: 'FocusUp',
          baseUrl: 'https://api.example.com',
          databaseName: 'focus_up.sqlite',
          connectTimeout: Duration(seconds: 30),
          receiveTimeout: Duration(seconds: 30),
          enableNetworkLog: false,
        );
    }
  }

  EnvironmentConfig copyWith({
    String? appName,
    String? baseUrl,
    String? databaseName,
    Duration? connectTimeout,
    Duration? receiveTimeout,
    bool? enableNetworkLog,
  }) {
    final normalizedBaseUrl = baseUrl == null || baseUrl.isEmpty
        ? this.baseUrl
        : baseUrl;

    return EnvironmentConfig(
      appName: appName ?? this.appName,
      baseUrl: normalizedBaseUrl,
      databaseName: databaseName ?? this.databaseName,
      connectTimeout: connectTimeout ?? this.connectTimeout,
      receiveTimeout: receiveTimeout ?? this.receiveTimeout,
      enableNetworkLog: enableNetworkLog ?? this.enableNetworkLog,
    );
  }
}
