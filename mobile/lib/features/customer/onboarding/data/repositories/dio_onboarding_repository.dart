import 'package:dio/dio.dart';

import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/network/api_response_parser.dart';
import 'package:mobile/core/network/network_exceptions.dart';

import '../../domain/entities/onboarding_options_entity.dart';
import '../../domain/entities/onboarding_preferences.dart';
import '../../domain/repositories/onboarding_repository.dart';

class DioOnboardingRepository implements OnboardingRepository {
  final Dio _dio;

  DioOnboardingRepository(this._dio);

  @override
  Future<OnboardingOptionsEntity> getOptions() async {
    try {
      final response = await _dio.get(ApiEndpoints.onboardingOptions);
      return OnboardingOptionsEntity.fromJson(
        ApiResponseParser.dataMap(response),
      );
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }

  @override
  Future<OnboardingPreferences> getCurrentPreferences() async {
    try {
      final response = await _dio.get(ApiEndpoints.onboarding);
      return OnboardingPreferences.fromJson(
        ApiResponseParser.dataMap(response),
      );
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }

  @override
  Future<void> saveOnboardingData(OnboardingPreferences preferences) async {
    try {
      final response = await _dio.put(
        ApiEndpoints.onboarding,
        data: preferences.toJson(),
      );
      ApiResponseParser.ensureSuccess(response);
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }

  @override
  Future<void> completeOnboarding() async {
    try {
      final response = await _dio.post(ApiEndpoints.onboardingComplete);
      ApiResponseParser.ensureSuccess(response);
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }

  @override
  Future<void> skipOnboarding() async {
    try {
      final response = await _dio.post(ApiEndpoints.onboardingSkip);
      ApiResponseParser.ensureSuccess(response);
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }
}
