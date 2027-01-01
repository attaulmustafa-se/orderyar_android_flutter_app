import '../core/network/dio_client.dart';

class PromoVideoModel {
  const PromoVideoModel({
    required this.id,
    required this.title,
    required this.videoUrl,
    this.caption,
    this.thumbnailUrl,
    this.targetMenuItemId,
  });

  final String id;
  final String title;
  final String? caption;
  final String videoUrl;
  final String? thumbnailUrl;
  final String? targetMenuItemId;

  factory PromoVideoModel.fromJson(Map<String, dynamic> json) => PromoVideoModel(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        caption: json['caption'] as String?,
        videoUrl: json['video_url']?.toString() ?? '',
        thumbnailUrl: json['thumbnail_url'] as String?,
        targetMenuItemId: json['target_menu_item_id'] as String?,
      );
}

class AppNotificationModel {
  const AppNotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.kind,
    required this.isRead,
    required this.createdAt,
    this.orderNumber,
    this.promoCode,
  });

  final String id;
  final String title;
  final String body;
  final String kind;
  final String? orderNumber;
  final String? promoCode;
  final bool isRead;
  final DateTime createdAt;

  factory AppNotificationModel.fromJson(Map<String, dynamic> json) => AppNotificationModel(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        body: json['body']?.toString() ?? '',
        kind: json['kind']?.toString() ?? 'system',
        orderNumber: json['order_number'] as String?,
        promoCode: json['promo_code'] as String?,
        isRead: json['is_read'] == true,
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
      );
}

class SavedAddressModel {
  const SavedAddressModel({
    required this.id,
    required this.label,
    required this.addressText,
    this.areaLabel,
    this.lat,
    this.lng,
    this.isDefault = false,
  });

  final String id;
  final String label;
  final String addressText;
  final String? areaLabel;
  final double? lat;
  final double? lng;
  final bool isDefault;

  factory SavedAddressModel.fromJson(Map<String, dynamic> json) => SavedAddressModel(
        id: json['id']?.toString() ?? '',
        label: json['label']?.toString() ?? 'Address',
        addressText: json['address_text']?.toString() ?? '',
        areaLabel: json['area_label'] as String?,
        lat: (json['lat'] as num?)?.toDouble(),
        lng: (json['lng'] as num?)?.toDouble(),
        isDefault: json['is_default'] == true,
      );

  Map<String, dynamic> toDeliveryLocation() => <String, dynamic>{
        'address_text': addressText,
        if (areaLabel != null && areaLabel!.isNotEmpty) 'area_label': areaLabel,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
      };
}

class PromoVideoService {
  PromoVideoService(this._client);
  final DioClient _client;

  Future<PromoVideoModel?> fetchActiveVideo() async {
    final res = await _client.dio.get<dynamic>('/promo-video');
    if (res.data == null || res.data is! Map<String, dynamic>) return null;
    return PromoVideoModel.fromJson(res.data as Map<String, dynamic>);
  }
}

class NotificationService {
  NotificationService(this._client);
  final DioClient _client;

  Future<List<AppNotificationModel>> fetchMine() async {
    final res = await _client.dio.get<List<dynamic>>('/notifications/my');
    return (res.data ?? const <dynamic>[])
        .map((e) => AppNotificationModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<int> fetchUnreadCount() async {
    final res = await _client.dio.get<Map<String, dynamic>>('/notifications/my/unread-count');
    return (res.data?['unread'] as num?)?.toInt() ?? 0;
  }

  Future<void> markRead(String id) async {
    await _client.dio.patch<dynamic>('/notifications/$id/read');
  }

  Future<void> markAllRead() async {
    await _client.dio.post<dynamic>('/notifications/read-all');
  }
}

class CustomerPrefsService {
  CustomerPrefsService(this._client);
  final DioClient _client;

  Future<List<String>> fetchFavorites() async {
    final res = await _client.dio.get<List<dynamic>>('/users/me/favorites');
    return (res.data ?? const <dynamic>[]).map((e) => e.toString()).toList();
  }

  Future<List<String>> addFavorite(String itemId) async {
    final res = await _client.dio.post<List<dynamic>>('/users/me/favorites/$itemId');
    return (res.data ?? const <dynamic>[]).map((e) => e.toString()).toList();
  }

  Future<List<String>> removeFavorite(String itemId) async {
    final res = await _client.dio.delete<List<dynamic>>('/users/me/favorites/$itemId');
    return (res.data ?? const <dynamic>[]).map((e) => e.toString()).toList();
  }

  Future<List<SavedAddressModel>> fetchAddresses() async {
    final res = await _client.dio.get<List<dynamic>>('/users/me/addresses');
    return (res.data ?? const <dynamic>[])
        .map((e) => SavedAddressModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<SavedAddressModel>> addAddress({
    required String label,
    required String addressText,
    String? areaLabel,
    double? lat,
    double? lng,
    bool isDefault = false,
  }) async {
    final res = await _client.dio.post<List<dynamic>>(
      '/users/me/addresses',
      data: <String, dynamic>{
        'label': label,
        'address_text': addressText,
        if (areaLabel != null && areaLabel.isNotEmpty) 'area_label': areaLabel,
        'lat': ?lat,
        'lng': ?lng,
        'is_default': isDefault,
      },
    );
    return (res.data ?? const <dynamic>[])
        .map((e) => SavedAddressModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<SavedAddressModel>> setDefaultAddress(String addressId) async {
    final res = await _client.dio.patch<List<dynamic>>('/users/me/addresses/$addressId/default');
    return (res.data ?? const <dynamic>[])
        .map((e) => SavedAddressModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<SavedAddressModel>> deleteAddress(String addressId) async {
    final res = await _client.dio.delete<List<dynamic>>('/users/me/addresses/$addressId');
    return (res.data ?? const <dynamic>[])
        .map((e) => SavedAddressModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
