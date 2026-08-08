import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_up/core/network/api_exceptions.dart';

void main() {
  test('maps connection timeout to a friendly message', () {
    final exception = ApiException.fromDioException(
      DioException(
        requestOptions: RequestOptions(path: '/auth/login'),
        type: DioExceptionType.connectionTimeout,
      ),
    );

    expect(exception.message, contains('quá thời gian'));
  });

  test('uses backend error message for a bad response', () {
    final request = RequestOptions(path: '/auth/login');
    final exception = ApiException.fromDioException(
      DioException(
        requestOptions: request,
        response: Response<Map<String, dynamic>>(
          requestOptions: request,
          statusCode: 401,
          data: const {'message': 'Invalid credentials'},
        ),
        type: DioExceptionType.badResponse,
      ),
    );

    expect(exception.message, 'Invalid credentials');
    expect(exception.statusCode, 401);
  });
}
