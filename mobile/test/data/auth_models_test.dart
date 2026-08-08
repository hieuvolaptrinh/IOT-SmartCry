import 'package:flutter_test/flutter_test.dart';
import 'package:focus_up/data/model/auth_response_model.dart';
import 'package:focus_up/data/model/user_model.dart';

void main() {
  group('AuthResponseModel', () {
    test('parses token with nested user envelope', () {
      final model = AuthResponseModel.fromJson({
        'accessToken': 'token-1',
        'data': {
          'user': {'id': 'user-1', 'userName': 'demo', 'fullName': 'Demo User'},
        },
      });

      expect(model.accessToken, 'token-1');
      expect(model.user.id, 'user-1');
      expect(model.user.userName, 'demo');
    });

    test('parses token and user from data payload', () {
      final model = AuthResponseModel.fromJson({
        'data': {
          'access_token': 'token-2',
          'id': 42,
          'username': 'focus',
          'displayName': 'Focus User',
        },
      });

      expect(model.accessToken, 'token-2');
      expect(model.user.id, '42');
      expect(model.user.fullName, 'Focus User');
    });
  });

  test('UserModel maps to domain and local entities', () {
    const model = UserModel(
      id: 'user-1',
      userName: 'demo',
      email: 'demo@focusup.app',
      fullName: 'Demo User',
    );

    expect(model.toEntity().id, 'user-1');
    expect(model.toEntity().userName, 'demo');
    expect(model.toLocalEntity().email, 'demo@focusup.app');
  });
}
