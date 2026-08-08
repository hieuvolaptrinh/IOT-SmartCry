abstract final class ApiEndpoints {
  static const String login = '/auth/login';

  // Extension points cho các vertical slice auth tiếp theo.
  static const String logout = '/auth/logout';
  static const String me = '/users/me';
}
