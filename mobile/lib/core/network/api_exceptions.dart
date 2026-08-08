import 'package:dio/dio.dart';

class ApiException implements Exception {
  const ApiException({required this.message, this.statusCode, this.data});

  final String message;
  final int? statusCode;
  final Object? data;

  factory ApiException.fromDioException(DioException error) {
    final response = error.response;
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiException(
          message: 'Kết nối quá thời gian. Vui lòng thử lại.',
        );
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return const ApiException(
          message: 'Không thể kết nối mạng. Vui lòng kiểm tra Internet.',
        );
      case DioExceptionType.badResponse:
        return ApiException(
          message: _responseMessage(response),
          statusCode: response?.statusCode,
          data: response?.data,
        );
      case DioExceptionType.cancel:
        return const ApiException(message: 'Yêu cầu đã bị hủy.');
      case DioExceptionType.unknown:
        return ApiException(
          message: error.message ?? 'Đã xảy ra lỗi không xác định.',
        );
    }
  }

  static String _responseMessage(Response<dynamic>? response) {
    final data = response?.data;
    if (data is Map<String, dynamic>) {
      final value = data['message'] ?? data['error'] ?? data['detail'];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }

    final statusCode = response?.statusCode;
    return switch (statusCode) {
      400 => 'Dữ liệu gửi lên không hợp lệ.',
      401 => 'Tên đăng nhập hoặc mật khẩu không đúng.',
      403 => 'Bạn không có quyền thực hiện thao tác này.',
      404 => 'Không tìm thấy dữ liệu.',
      int code when code >= 500 =>
        'Máy chủ đang gặp sự cố. Vui lòng thử lại sau.',
      _ => 'Không thể hoàn thành yêu cầu.',
    };
  }

  @override
  String toString() => message;
}
