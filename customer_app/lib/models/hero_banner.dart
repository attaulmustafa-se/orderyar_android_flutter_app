/// Home screen Hero Banner poster model (supports both live Admin Web URLs and bundled starter assets).
class HeroBanner {
  const HeroBanner({
    required this.id,
    required this.imageUrl,
    this.title,
    this.subtitle,
    this.badgeText,
    this.ctaLabel,
    this.targetRoute = '/menu',
    this.targetMenuItemId,
    this.displayOrder = 0,
    this.hideTextOverlay = false,
    this.isAsset = false,
  });

  final String id;
  final String imageUrl;
  final String? title;
  final String? subtitle;
  final String? badgeText;
  final String? ctaLabel;
  final String targetRoute;
  final String? targetMenuItemId;
  final int displayOrder;
  final bool hideTextOverlay;
  final bool isAsset;

  factory HeroBanner.fromJson(Map<String, dynamic> json) {
    return HeroBanner(
      id: json['id']?.toString() ?? '',
      imageUrl: json['image_url']?.toString() ?? '',
      title: json['title'] as String?,
      subtitle: json['subtitle'] as String?,
      badgeText: json['badge_text'] as String?,
      ctaLabel: json['cta_label'] as String?,
      targetRoute: (json['target_route'] as String?)?.trim().isNotEmpty == true
          ? (json['target_route'] as String).trim()
          : '/menu',
      targetMenuItemId: (json['target_menu_item_id'] as String?)?.trim().isNotEmpty == true
          ? (json['target_menu_item_id'] as String).trim()
          : null,
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 0,
      hideTextOverlay: json['hide_text_overlay'] as bool? ?? false,
      isAsset: false,
    );
  }

  /// Gorgeous built-in Orderyar Bistro posters shown until Admin publishes custom posters in Admin Web.
  static const List<HeroBanner> defaultPosters = <HeroBanner>[
    HeroBanner(
      id: 'default-hero-feast',
      imageUrl: 'assets/posters/hero_feast.jpg',
      badgeText: 'ORDERYAR BISTRO',
      title: 'Smoky Charcoal Feasts,\nCrafted Fresh Daily',
      subtitle: 'Customize spice levels, toppings, sides & drinks.',
      ctaLabel: 'Explore Menu',
      targetRoute: '/menu',
      displayOrder: 0,
      hideTextOverlay: false,
      isAsset: true,
    ),
    HeroBanner(
      id: 'default-weekend-sale',
      imageUrl: 'assets/posters/promo_weekend_sale.jpg',
      targetRoute: '/menu',
      displayOrder: 1,
      hideTextOverlay: true,
      isAsset: true,
    ),
    HeroBanner(
      id: 'default-family-platter',
      imageUrl: 'assets/posters/promo_family_platter.jpg',
      badgeText: 'FAMILY PLATTER',
      title: 'Grand BBQ Feast\nFresh Off The Grill',
      subtitle: 'Seekh kebabs, tikka, malai boti, pulao & mint chutney.',
      ctaLabel: 'Order Now',
      targetRoute: '/menu',
      displayOrder: 2,
      hideTextOverlay: false,
      isAsset: true,
    ),
  ];
}
