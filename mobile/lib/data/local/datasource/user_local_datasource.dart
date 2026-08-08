import '../dao/user_dao.dart';
import '../entity/user_local_entity.dart';

abstract interface class UserLocalDataSource {
  Future<void> saveUser(UserLocalEntity user);
  Future<UserLocalEntity?> getUser();
  Future<void> clearUser();
}

class UserLocalDataSourceImpl implements UserLocalDataSource {
  const UserLocalDataSourceImpl(this._userDao);

  final UserDao _userDao;

  @override
  Future<void> saveUser(UserLocalEntity user) {
    return _userDao.upsertUser(user);
  }

  @override
  Future<UserLocalEntity?> getUser() {
    return _userDao.getCurrentUser();
  }

  @override
  Future<void> clearUser() {
    return _userDao.clearUsers();
  }
}
