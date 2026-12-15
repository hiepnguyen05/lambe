import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/error/app_failure.dart';
import 'package:mobile/core/network/network_exceptions.dart';

void main() {
  group('ExceptionHandler.extractMessage', () {
    test('prefers AppFailure already attached on DioException', () {
      final err = DioException(
        requestOptions: RequestOptions(path: '/test'),
        error: const NetworkFailure('Mất kết nối mạng'),
      );
      expect(
        ExceptionHandler.extractMessage(err, fallback: 'Fallback'),
        'Mất kết nối mạng',
      );
    });

    test('parses backend validation message string or list', () {
      final listErr = DioException(
        requestOptions: RequestOptions(path: '/test'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/test'),
          statusCode: 400,
          data: {
            'message': ['Số điện thoại không hợp lệ', 'Thiếu tên'],
          },
        ),
      );
      expect(
        ExceptionHandler.extractMessage(listErr, fallback: 'Fallback'),
        'Số điện thoại không hợp lệ, Thiếu tên',
      );
    });

    test('uses fallback when server provides no custom message', () {
      final emptyBadResponse = DioException(
        requestOptions: RequestOptions(path: '/test'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/test'),
          statusCode: 500,
          data: const {},
        ),
      );
      expect(
        ExceptionHandler.extractMessage(emptyBadResponse, fallback: 'Lỗi ví'),
        'Lỗi ví',
      );
    });

    test('explains the exact wallet shortfall when going online', () {
      final err = DioException(
        requestOptions: RequestOptions(path: '/me/provider/availability/online'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(
            path: '/me/provider/availability/online',
          ),
          statusCode: 409,
          data: const {
            'code': 'PROVIDER_WALLET_BALANCE_TOO_LOW',
            'message': 'Số dư không đủ.',
            'availableBalance': 12500,
            'minimumBalance': 50000,
          },
        ),
      );

      expect(
        ExceptionHandler.extractMessage(err),
        'Số dư khả dụng 12.500đ. Cần tối thiểu 50.000đ để bật nhận đơn. '
        'Vui lòng nạp thêm 37.500đ.',
      );
    });
  });
}

