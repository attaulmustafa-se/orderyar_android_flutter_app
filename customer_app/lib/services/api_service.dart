import '../core/network/dio_client.dart';

/// Base REST API service exposing the shared Dio client and health check.
class ApiService {
  ApiService(this.client);

  final DioClient client;

  Future<Map<String, dynamic>> checkHealth() async {
    final response = await client.dio.get<Map<String, dynamic>>('/health');
    return response.data ?? <String, dynamic>{};
  }
}
