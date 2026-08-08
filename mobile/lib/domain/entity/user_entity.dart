import 'package:equatable/equatable.dart';

/// User thuần của domain, không phụ thuộc JSON, Dio hay Drift.
class UserEntity extends Equatable {
  const UserEntity({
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

  @override
  List<Object?> get props => [id, userName, email, fullName, avatarUrl, role];
}
