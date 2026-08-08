import '../../../domain/entity/user_entity.dart';

/// Local database entity for user table cache.
class UserLocalEntity {
  const UserLocalEntity({
    required this.id,
    this.userName,
    this.email,
    required this.fullName,
    this.avatarUrl,
    this.role,
  });

  final String id;
  final String? userName;
  final String? email;
  final String fullName;
  final String? avatarUrl;
  final String? role;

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
}
