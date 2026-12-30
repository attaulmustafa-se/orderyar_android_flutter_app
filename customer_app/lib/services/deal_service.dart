import '../core/network/dio_client.dart';
import '../models/deal.dart';

/// Fetches active exclusive combo/bundle Deals created in Admin Web.
class DealService {
  DealService(this._client);

  final DioClient _client;

  Future<List<DealModel>> fetchActiveDeals() async {
    final response = await _client.dio.get<List<dynamic>>('/deals');
    return (response.data ?? const <dynamic>[])
        .map((e) => DealModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
