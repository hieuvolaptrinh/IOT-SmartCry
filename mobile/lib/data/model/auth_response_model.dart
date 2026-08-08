import 'user_model.dart';

class AuthResponseModel {
  const AuthResponseModel({required this.accessToken, required this.user});

  final String accessToken;
  final UserModel user;

  factory AuthResponseModel.fromJson(Map<String, dynamic> json) {
    final nestedData = _map(json['data']);
    final payload = nestedData ?? json;
    final userJson = _map(payload['user']) ?? _map(json['user']) ?? payload;

    return AuthResponseModel(
      accessToken:
          _string(json['accessToken'] ?? json['access_token']) ??
          _string(payload['accessToken'] ?? payload['access_token']) ??
          '',
      user: UserModel.fromJson(userJson),
    );
  }

  static Map<String, dynamic>? _map(Object? value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return null;
  }

  static String? _string(Object? value) {
    final normalized = value?.toString().trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}
