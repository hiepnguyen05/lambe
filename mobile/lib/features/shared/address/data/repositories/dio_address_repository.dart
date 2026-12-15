import 'package:dio/dio.dart';

import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/network/api_response_parser.dart';
import 'package:mobile/core/network/network_exceptions.dart';

import '../../domain/entities/address_entity.dart';
import '../../domain/repositories/address_repository.dart';

class DioAddressRepository implements AddressRepository {
  final Dio _dio;

  DioAddressRepository(this._dio);

  @override
  Future<List<AddressEntity>> getAddresses() async {
    final response = await _request(() => _dio.get(ApiEndpoints.meAddresses));
    final list = ApiResponseParser.dataList(response);
    return list
        .map(
          (json) =>
              AddressEntity.fromJson(Map<String, dynamic>.from(json as Map)),
        )
        .toList();
  }

  @override
  Future<AddressEntity> createAddress(AddressEntity address) async {
    final response = await _request(
      () => _dio.post(ApiEndpoints.meAddresses, data: address.toJson()),
    );
    return AddressEntity.fromJson(ApiResponseParser.dataMap(response));
  }

  @override
  Future<AddressEntity> updateAddress(String id, AddressEntity address) async {
    final response = await _request(
      () => _dio.patch(ApiEndpoints.meAddress(id), data: address.toJson()),
    );
    return AddressEntity.fromJson(ApiResponseParser.dataMap(response));
  }

  @override
  Future<void> setDefaultAddress(String id) async {
    final response = await _request(
      () => _dio.put(ApiEndpoints.defaultAddress(id)),
    );
    ApiResponseParser.ensureSuccess(response);
  }

  @override
  Future<void> deleteAddress(String id) async {
    final response = await _request(
      () => _dio.delete(ApiEndpoints.meAddress(id)),
    );
    ApiResponseParser.ensureSuccess(response);
  }

  Future<Response<dynamic>> _request(
    Future<Response<dynamic>> Function() request,
  ) async {
    try {
      return await request();
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }
}
