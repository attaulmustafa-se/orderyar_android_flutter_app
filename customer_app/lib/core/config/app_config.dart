import 'package:flutter/foundation.dart';

/// Environment-based configuration loaded via `--dart-define`.
///
/// Example for physical Android device or production HTTPS backend:
/// `flutter run --dart-define=API_BASE_URL=https://api.orderyar.example/api/v1`
class AppConfig {
  const AppConfig._();

  static const String appName = 'Orderyar';

  static const String _definedApiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Defaults to Android emulator loopback (`10.0.2.2`) on Android and
  /// `localhost` on iOS simulators / desktop.
  static String get apiBaseUrl {
    if (_definedApiBaseUrl.isNotEmpty) {
      return _definedApiBaseUrl;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000/api/v1';
    }
    return 'http://localhost:8000/api/v1';
  }

  /// Backend origin without `/api/v1` for resolving uploaded images & 3D AR models.
  static String get apiOrigin => apiBaseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');

  /// Resolves relative backend media paths (e.g. `/uploads/menu/a.png`) to the active host.
  static String resolveMediaUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return trimmed;
    if (trimmed.startsWith('/')) {
      return '$apiOrigin$trimmed';
    }
    // Rewrite accidental localhost upload URLs from local dev to the configured phone/emulator host
    if (trimmed.contains('localhost:8000/uploads/') || trimmed.contains('127.0.0.1:8000/uploads/')) {
      final pathPart = trimmed.substring(trimmed.indexOf('/uploads/'));
      return '$apiOrigin$pathPart';
    }
    return trimmed;
  }

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 25);
  static const String authTokenStorageKey = 'orderyar_jwt_token';
}
