import '../../domain/entity/user_entity.dart';
import '../local/entity/user_local_entity.dart';

class UserModel {
  const UserModel({
    required this.id,
    required this.fullName,
    this.userName,
    this.email,
    this.avatarUrl,
    this.role,
  });

  final String id;
  final String? userName;
  final String? email;
  final String fullName;
  final String? avatarUrl;
  final String? role;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: _string(json['id'] ?? json['_id']),
      userName: _nullableString(json['userName'] ?? json['username']),
      email: _nullableString(json['email']),
      fullName:
          _nullableString(
            json['fullName'] ??
                json['displayName'] ??
                json['full_name'] ??
                json['name'],
          ) ??
          '',
      avatarUrl: _nullableString(json['avatarUrl'] ?? json['avatar_url']),
      role: _nullableString(json['role']),
    );
  }

  UserEntity toEntity() {
    return UserEntity(
      id: id,
      userName: userName,
      email: email,
      fullName: fullName,
      avatarUrl: avatarUrl,
      role: role,
    );
  }

  UserLocalEntity toLocalEntity() {
    return UserLocalEntity(
      id: id,
      userName: userName,
      email: email,
      fullName: fullName,
      avatarUrl: avatarUrl,
      role: role,
    );
  }

  static String _string(Object? value) => value?.toString().trim() ?? '';

  static String? _nullableString(Object? value) {
    final normalized = value?.toString().trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}
