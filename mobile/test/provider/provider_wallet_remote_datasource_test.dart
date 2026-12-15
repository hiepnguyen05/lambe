import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/provider/income/data/repositories/dio_provider_wallet_repository.dart';

class _RecordingDio implements Dio {
  Map<String, dynamic>? recordedQuery;

  @override
  Future<Response<T>> get<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    recordedQuery = queryParameters;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {'success': true, 'data': <dynamic>[]} as T,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('wallet history uses only API supported query parameters', () async {
    final dio = _RecordingDio();
    await DioProviderWalletRepository(dio).getTransactions(limit: 10);
    expect(dio.recordedQuery, {'limit': 10});
  });
}
