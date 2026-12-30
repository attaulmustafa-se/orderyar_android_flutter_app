import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';

/// Shared Dio HTTP client configured with base URL, secure JWT injection,
/// and production-friendly error translation.
class DioClient {
  DioClient({
    FlutterSecureStorage? storage,
    this.onUnauthorized,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        dio = Dio(
          BaseOptions(
            baseUrl: AppConfig.apiBaseUrl,
            connectTimeout: AppConfig.connectTimeout,
            receiveTimeout: AppConfig.receiveTimeout,
            headers: const <String, String>{
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
          ),
        ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.read(key: AppConfig.authTokenStorageKey);
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) {
          final status = error.response?.statusCode;
          final path = error.requestOptions.path;
          if (status == 401 && !path.contains('/auth/login')) {
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  final Dio dio;
  final FlutterSecureStorage _storage;
  final VoidCallback? onUnauthorized;

  Future<void> saveToken(String token) {
    return _storage.write(key: AppConfig.authTokenStorageKey, value: token);
  }

  Future<String?> readToken() {
    return _storage.read(key: AppConfig.authTokenStorageKey);
  }

  Future<void> clearToken() {
    return _storage.delete(key: AppConfig.authTokenStorageKey);
  }

  static String extractErrorMessage(Object error) {
    if (error is DioException) {
      // Connectivity & timeout failures
      if (error.type == DioExceptionType.connectionError) {
        return 'No internet connection or cannot reach Orderyar server (${AppConfig.apiBaseUrl}).';
      }
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return 'The request timed out. Please check your connection and try again.';
      }

      final status = error.response?.statusCode;
      final data = error.response?.data;

      if (data is Map<String, dynamic>) {
        // Structured insufficient-stock conflict from FastAPI
        if (status == 409 && data['available'] != null && data['requested'] != null) {
          return 'Insufficient inventory: requested ${data['requested']}, '
              'only ${data['available']} available right now.';
        }
        final detail = data['detail'];
        if (detail is String && detail.trim().isNotEmpty) {
          return detail.trim();
        }
        if (detail is List && detail.isNotEmpty) {
          final first = detail.first;
          if (first is Map<String, dynamic> && first['msg'] != null) {
            return first['msg'].toString();
          }
        }
      }

      // Status-specific clear fallbacks
      if (status == 401) {
        return 'Your session has expired or credentials are invalid. Please sign in again.';
      }
      if (status == 403) {
        return 'You do not have permission to perform this action.';
      }
      if (status == 404) {
        return 'The requested record was not found.';
      }
      if (status == 503) {
        return 'The AI assistant service is temporarily unavailable. Please try again later.';
      }
      if (status != null && status >= 500) {
        return 'The Orderyar server encountered an error. Please try again shortly.';
      }
      if (error.response == null || data == null || data.toString().trim().isEmpty) {
        return 'Received an empty response from the server. Please retry.';
      }
      return error.message ?? 'Network request failed.';
    }
    return error.toString();
  }
}

typedef VoidCallback = void Function();
