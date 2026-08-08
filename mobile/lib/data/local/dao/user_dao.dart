import '../database/app_database.dart';
import '../entity/user_local_entity.dart';

class UserDao {
  const UserDao(this._database);

  final AppDatabase _database;

  Future<void> upsertUser(UserLocalEntity user) {
    return _database.customStatement(
      '''
      INSERT INTO users (
        id, user_name, email, full_name, avatar_url, role, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        user_name = excluded.user_name,
        email = excluded.email,
        full_name = excluded.full_name,
        avatar_url = excluded.avatar_url,
        role = excluded.role,
        updated_at = excluded.updated_at
      ''',
      [
        user.id,
        user.userName,
        user.email,
        user.fullName,
        user.avatarUrl,
        user.role,
        DateTime.now().toIso8601String(),
      ],
    );
  }

  Future<UserLocalEntity?> getCurrentUser() async {
    final row = await _database.customSelect('''
      SELECT id, user_name, email, full_name, avatar_url, role
      FROM users
      ORDER BY updated_at DESC
      LIMIT 1
      ''', readsFrom: const {}).getSingleOrNull();

    if (row == null) {
      return null;
    }

    return UserLocalEntity(
      id: row.read<String>('id'),
      userName: row.readNullable<String>('user_name'),
      email: row.readNullable<String>('email'),
      fullName: row.read<String>('full_name'),
      avatarUrl: row.readNullable<String>('avatar_url'),
      role: row.readNullable<String>('role'),
    );
  }

  Future<void> clearUsers() {
    return _database.customStatement('DELETE FROM users');
  }
}
