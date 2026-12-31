import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/network/dio_client.dart';
import '../models/user.dart';
import '../services/auth_service.dart';

/// Authentication state provider backed by secure JWT storage.
class AuthProvider extends ChangeNotifier {
  AuthProvider(this._authService, this._dioClient);

  final AuthService _authService;
  final DioClient _dioClient;

  AppUser? _user;
  bool _loading = false;
  bool _initialized = false;
  String? _error;

  AppUser? get user => _user;
  bool get loading => _loading;
  bool get initialized => _initialized;
  bool get isAuthenticated => _user != null;
  bool get isAdmin => _user?.isAdmin ?? false;
  String? get error => _error;

  Future<void> restoreSession() async {
    final token = await _dioClient.readToken();
    if (token == null || token.isEmpty) {
      _initialized = true;
      notifyListeners();
      return;
    }
    try {
      _user = await _authService.fetchCurrentUser();
    } on DioException catch (err) {
      // Only clear saved credentials when the server explicitly rejects the token (401/403).
      // Transient offline/network timeouts keep the user's session intact.
      final code = err.response?.statusCode;
      if (code == 401 || code == 403) {
        await _authService.logout();
        _user = null;
      }
    } catch (_) {
      // Keep token on unknown transient errors
    } finally {
      _initialized = true;
      notifyListeners();
    }
  }

  Future<bool> login({required String email, required String password}) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _user = await _authService.login(email: email, password: password);
      return true;
    } catch (err) {
      _error = DioClient.extractErrorMessage(err);
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  }) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _user = await _authService.register(
        name: name,
        email: email,
        password: password,
        phone: phone,
      );
      return true;
    } catch (err) {
      _error = DioClient.extractErrorMessage(err);
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<bool> updateProfile({required String name, String? phone}) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _user = await _authService.updateProfile(name: name, phone: phone);
      return true;
    } catch (err) {
      _error = DioClient.extractErrorMessage(err);
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  Future<void> handleUnauthorized() async {
    if (_user == null) return;
    await _authService.logout();
    _user = null;
    notifyListeners();
  }

  Future<void> logout() async {
    await _authService.logout();
    _user = null;
    _error = null;
    notifyListeners();
  }
}
