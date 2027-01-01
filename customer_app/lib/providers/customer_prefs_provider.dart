import 'package:flutter/foundation.dart';

import '../services/extra_services.dart';

/// Reactive state for customer Favorites, Saved Delivery Addresses, and Unread Notifications.
class CustomerPrefsProvider extends ChangeNotifier {
  CustomerPrefsProvider({
    required this.prefsService,
    required this.notificationService,
  });

  final CustomerPrefsService prefsService;
  final NotificationService notificationService;

  Set<String> _favoriteIds = <String>{};
  List<SavedAddressModel> _addresses = const <SavedAddressModel>[];
  int _unreadNotifications = 0;

  Set<String> get favoriteIds => _favoriteIds;
  List<SavedAddressModel> get addresses => _addresses;
  int get unreadNotifications => _unreadNotifications;

  bool isFavorite(String itemId) => _favoriteIds.contains(itemId);

  SavedAddressModel? get defaultAddress {
    if (_addresses.isEmpty) return null;
    for (final a in _addresses) {
      if (a.isDefault) return a;
    }
    return _addresses.first;
  }

  Future<void> syncAll() async {
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        prefsService.fetchFavorites().catchError((_) => <String>[]),
        prefsService.fetchAddresses().catchError((_) => <SavedAddressModel>[]),
        notificationService.fetchUnreadCount().catchError((_) => 0),
      ]);
      _favoriteIds = (results[0] as List<String>).toSet();
      _addresses = results[1] as List<SavedAddressModel>;
      _unreadNotifications = results[2] as int;
      notifyListeners();
    } catch (_) {}
  }

  void clear() {
    _favoriteIds = <String>{};
    _addresses = const <SavedAddressModel>[];
    _unreadNotifications = 0;
    notifyListeners();
  }

  Future<void> refreshUnread() async {
    try {
      _unreadNotifications = await notificationService.fetchUnreadCount();
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> toggleFavorite(String itemId) async {
    final wasFav = _favoriteIds.contains(itemId);
    // Optimistic update
    if (wasFav) {
      _favoriteIds = Set<String>.from(_favoriteIds)..remove(itemId);
    } else {
      _favoriteIds = Set<String>.from(_favoriteIds)..add(itemId);
    }
    notifyListeners();
    try {
      final updated = wasFav
          ? await prefsService.removeFavorite(itemId)
          : await prefsService.addFavorite(itemId);
      _favoriteIds = updated.toSet();
      notifyListeners();
      return !wasFav;
    } catch (_) {
      // Revert on failure
      if (wasFav) {
        _favoriteIds = Set<String>.from(_favoriteIds)..add(itemId);
      } else {
        _favoriteIds = Set<String>.from(_favoriteIds)..remove(itemId);
      }
      notifyListeners();
      rethrow;
    }
  }

  Future<void> addAddress({
    required String label,
    required String addressText,
    String? areaLabel,
    double? lat,
    double? lng,
    bool isDefault = false,
  }) async {
    _addresses = await prefsService.addAddress(
      label: label,
      addressText: addressText,
      areaLabel: areaLabel,
      lat: lat,
      lng: lng,
      isDefault: isDefault,
    );
    notifyListeners();
  }

  Future<void> setDefaultAddress(String addressId) async {
    _addresses = await prefsService.setDefaultAddress(addressId);
    notifyListeners();
  }

  Future<void> deleteAddress(String addressId) async {
    _addresses = await prefsService.deleteAddress(addressId);
    notifyListeners();
  }

  void setUnreadCount(int count) {
    _unreadNotifications = count < 0 ? 0 : count;
    notifyListeners();
  }
}
