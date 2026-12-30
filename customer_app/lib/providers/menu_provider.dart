import 'package:flutter/foundation.dart';

import '../core/network/dio_client.dart';
import '../models/category.dart';
import '../models/menu_item.dart';
import '../services/menu_service.dart';

/// Menu & categories state provider loaded live from FastAPI.
class MenuProvider extends ChangeNotifier {
  MenuProvider(this._menuService);

  final MenuService _menuService;

  List<FoodCategory> _categories = <FoodCategory>[];
  List<MenuItem> _items = <MenuItem>[];
  bool _loading = false;
  String? _error;

  List<FoodCategory> get categories => _categories;
  List<MenuItem> get items => _items;
  bool get loading => _loading;
  String? get error => _error;

  Future<void> loadMenu({String? categoryId, String? search}) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _menuService.fetchCategories(),
        _menuService.fetchMenuItems(categoryId: categoryId, search: search),
      ]);
      _categories = results[0] as List<FoodCategory>;
      _items = results[1] as List<MenuItem>;
    } catch (err) {
      _error = DioClient.extractErrorMessage(err);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
