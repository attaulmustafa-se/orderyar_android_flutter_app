import '../core/network/dio_client.dart';
import '../models/category.dart';
import '../models/menu_item.dart';

/// Menu & categories service connected to FastAPI `/categories` and `/menu`.
class MenuService {
  MenuService(this._client);

  final DioClient _client;

  Future<List<FoodCategory>> fetchCategories({bool activeOnly = true}) async {
    final response = await _client.dio.get<List<dynamic>>(
      '/categories',
      queryParameters: <String, dynamic>{'active_only': activeOnly},
    );
    return (response.data ?? const <dynamic>[])
        .map((e) => FoodCategory.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<MenuItem>> fetchMenuItems({
    String? categoryId,
    String? search,
    bool availableOnly = false,
    double? maxPrice,
  }) async {
    final response = await _client.dio.get<List<dynamic>>(
      '/menu',
      queryParameters: <String, dynamic>{
        if (categoryId != null && categoryId.isNotEmpty) 'category_id': categoryId,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (availableOnly) 'available_only': true,
        'max_price': ?maxPrice,
      },
    );
    return (response.data ?? const <dynamic>[])
        .map((e) => MenuItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<MenuItem> fetchMenuItemById(String itemId) async {
    final response = await _client.dio.get<Map<String, dynamic>>('/menu/$itemId');
    return MenuItem.fromJson(response.data!);
  }
}
