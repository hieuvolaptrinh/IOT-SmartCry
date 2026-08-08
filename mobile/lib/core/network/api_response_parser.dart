import 'api_exceptions.dart';

abstract final class ApiResponseParser {
  static Map<String, dynamic> body(Object? value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    throw const ApiException(
      message: 'Dữ liệu phản hồi từ máy chủ không hợp lệ.',
    );
  }
}
