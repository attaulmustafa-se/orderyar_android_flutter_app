import '../core/network/dio_client.dart';
import '../models/user.dart';

/// Authentication service connected to FastAPI `/auth/*` endpoints.
class AuthService {
  AuthService(this._client);

  final DioClient _client;

  Future<AppUser> login({required String email, required String password}) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: <String, dynamic>{'email': email, 'password': password},
    );
    final data = response.data!;
    await _client.saveToken(data['access_token'] as String);
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  }) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      '/auth/register',
      data: <String, dynamic>{
        'name': name,
        'email': email,
        'password': password,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
      },
    );
    final data = response.data!;
    await _client.saveToken(data['access_token'] as String);
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<AppUser> fetchCurrentUser() async {
    final response = await _client.dio.get<Map<String, dynamic>>('/auth/me');
    return AppUser.fromJson(response.data!);
  }

  Future<AppUser> updateProfile({String? name, String? phone}) async {
    final response = await _client.dio.patch<Map<String, dynamic>>(
      '/users/me',
      data: <String, dynamic>{
        if (name != null) 'name': name.trim(),
        'phone': (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null,
      },
    );
    return AppUser.fromJson(response.data!);
  }

  Future<void> logout() => _client.clearToken();
}
