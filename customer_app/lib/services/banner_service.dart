import '../core/network/dio_client.dart';
import '../models/hero_banner.dart';

/// Fetches live Admin-managed Hero Banner posters from FastAPI.
class BannerService {
  BannerService(this._client);

  final DioClient _client;

  Future<List<HeroBanner>> fetchActiveBanners() async {
    final response = await _client.dio.get<List<dynamic>>('/banners');
    return (response.data ?? const <dynamic>[])
        .map((e) => HeroBanner.fromJson(e as Map<String, dynamic>))
        .where((b) => b.imageUrl.trim().isNotEmpty)
        .toList();
  }
}
