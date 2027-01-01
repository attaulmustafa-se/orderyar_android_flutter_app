import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/deal.dart';
import '../../models/hero_banner.dart';
import '../../models/menu_item.dart';
import '../../models/voucher_qr.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/customer_prefs_provider.dart';
import '../../providers/locale_provider.dart';
import '../../providers/menu_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/banner_service.dart';
import '../../services/deal_service.dart';
import '../../services/extra_services.dart';
import '../../services/feature_services.dart';
import '../../widgets/common/dish_image.dart';
import '../../widgets/common/state_views.dart';
import '../../widgets/home/promo_video_card.dart';
import '../../widgets/menu/food_card.dart';

/// Full scrollable Orderyar Bistro Home Feed (Light & Warm Evening Dark Mode).
/// Uses 100% live backend data (categories, menu items, vouchers, AR availability).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final PageController _promoCtrl = PageController(viewportFraction: 1.0);
  final PageController _featuredCtrl = PageController(viewportFraction: 0.84);
  Timer? _autoSlideTimer;
  int _promoIdx = 0;
  int _featuredIdx = 0;
  List<VoucherModel> _vouchers = const <VoucherModel>[];
  List<HeroBanner> _liveBanners = const <HeroBanner>[];
  List<DealModel> _deals = const <DealModel>[];
  PromoVideoModel? _promoVideo;

  List<HeroBanner> get _activeBanners =>
      _liveBanners.isNotEmpty ? _liveBanners : HeroBanner.defaultPosters;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshHomeData();
    });
    _autoSlideTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_promoCtrl.hasClients) return;
      final count = _activeBanners.length;
      if (count <= 1) return;
      final next = (_promoIdx + 1) % count;
      _promoCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshHomeData();
    }
  }

  Future<void> _refreshHomeData() async {
    final menu = context.read<MenuProvider>();
    if (menu.items.isEmpty && !menu.loading) menu.loadMenu();
    _loadVouchers();
    _loadBanners();
    _loadDeals();
    _loadPromoVideo();
    if (context.read<AuthProvider>().isAuthenticated) {
      context.read<CustomerPrefsProvider>().refreshUnread();
    }
  }

  Future<void> _loadPromoVideo() async {
    try {
      final vid = await context.read<PromoVideoService>().fetchActiveVideo();
      if (mounted) setState(() => _promoVideo = vid);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoSlideTimer?.cancel();
    _promoCtrl.dispose();
    _featuredCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadVouchers() async {
    try {
      final list = await context.read<VoucherService>().fetchAvailable();
      if (mounted) setState(() => _vouchers = list);
    } catch (_) {}
  }

  Future<void> _loadBanners() async {
    try {
      final list = await context.read<BannerService>().fetchActiveBanners();
      if (mounted) {
        setState(() {
          _liveBanners = list;
          if (_promoIdx >= _activeBanners.length) _promoIdx = 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadDeals() async {
    try {
      final list = await context.read<DealService>().fetchActiveDeals();
      if (mounted) setState(() => _deals = list);
    } catch (_) {}
  }

  void _handleBannerTap(HeroBanner banner) {
    if (banner.targetMenuItemId != null && banner.targetMenuItemId!.isNotEmpty) {
      context.push('/menu/${banner.targetMenuItemId}');
      return;
    }
    _navigateBannerRoute(banner.targetRoute);
  }

  void _navigateBannerRoute(String route) {
    final clean = route.trim();
    if (clean == '/qr-scan' || clean == '/cart' || clean == '/categories') {
      context.push(clean);
    } else if (clean == '/assistant' || clean == '/orders' || clean == '/menu' || clean == '/') {
      context.go(clean);
    } else {
      context.go('/menu');
    }
  }

  IconData _categoryIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('bbq') || lower.contains('grill') || lower.contains('tikka')) {
      return Icons.local_fire_department_rounded;
    }
    if (lower.contains('karahi') || lower.contains('curry') || lower.contains('desi')) {
      return Icons.soup_kitchen_rounded;
    }
    if (lower.contains('biryani') || lower.contains('rice') || lower.contains('pulao')) {
      return Icons.rice_bowl_rounded;
    }
    if (lower.contains('burger') || lower.contains('fast') || lower.contains('wrap')) {
      return Icons.lunch_dining_rounded;
    }
    if (lower.contains('pizza')) return Icons.local_pizza_rounded;
    if (lower.contains('drink') || lower.contains('bever') || lower.contains('lassi')) {
      return Icons.local_drink_rounded;
    }
    if (lower.contains('dessert') || lower.contains('sweet') || lower.contains('cake')) {
      return Icons.cake_rounded;
    }
    if (lower.contains('bread') || lower.contains('naan') || lower.contains('roti')) {
      return Icons.bakery_dining_rounded;
    }
    return Icons.restaurant_menu_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final menu = context.watch<MenuProvider>();
    final cart = context.watch<CartProvider>();
    final localeProv = context.watch<LocaleProvider>();
    final themeProv = context.watch<ThemeProvider>();
    final s = localeProv.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final firstName = auth.user?.name.split(' ').first ?? 'Guest';

    final allItems = menu.items;
    final saleItems = allItems.where((i) => i.isOnSale).toList()
      ..sort((a, b) => b.salePercent.compareTo(a.salePercent));
    final bestsellers = allItems.where((i) => i.tags.contains('bestseller')).toList();
    final featured = (bestsellers.isNotEmpty ? bestsellers : allItems).take(6).toList();
    final budgetBites = allItems.where((i) => i.price <= 600).toList()
      ..sort((a, b) => a.price.compareTo(b.price));
    final quickPrep = allItems.where((i) => i.prepTimeMinutes <= 15).toList()
      ..sort((a, b) => a.prepTimeMinutes.compareTo(b.prepTimeMinutes));
    final arItems = allItems.where((i) => i.hasArModel).toList();
    final popularGrid = allItems.take(12).toList();

    final circleBg = isDark ? AppTheme.darkSurface : Colors.white;
    final borderClr = isDark ? AppTheme.darkBorder : AppTheme.sandBorder;
    final titleInk = isDark ? AppTheme.darkText : AppTheme.espresso;
    final mutedInk = isDark ? AppTheme.darkMuted : AppTheme.muted;
    final subInk = isDark ? AppTheme.darkPrimary : AppTheme.crimsonPrice;

    final banners = _activeBanners;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppTheme.saffron,
          onRefresh: () async {
            await Future.wait<void>(<Future<void>>[
              menu.loadMenu(),
              _loadVouchers(),
              _loadBanners(),
              _loadDeals(),
              _loadPromoVideo(),
            ]);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 114),
            children: <Widget>[
              // 1. Brand-Driven Crest Greeting Header Band
              Container(
                padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                decoration: BoxDecoration(
                  gradient: isDark
                      ? const LinearGradient(
                          colors: <Color>[Color(0xFF421827), Color(0xFF231C20)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : const LinearGradient(
                          colors: <Color>[Color(0xFFFFF5EE), Color(0xFFF3DDDD)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: AppTheme.amberWarm.withValues(alpha: isDark ? 0.50 : 0.35),
                    width: 1.2,
                  ),
                  boxShadow: AppTheme.softShadow(isDark),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    // Brand Crest Logo
                    Container(
                      height: 44,
                      width: 44,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppTheme.saffron,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppTheme.amberWarm, width: 1.5),
                      ),
                      child: ClipOval(
                        child: Image.asset('assets/images/orderyar_logo.png', fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'ORDERYAR BISTRO',
                            style: TextStyle(
                              fontSize: 9.8,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.6,
                              color: isDark ? AppTheme.amberWarm : AppTheme.saffron,
                            ),
                          ),
                          Text(
                            'Salam, $firstName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 20.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              color: titleInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Compact Language Switcher pill
                    PopupMenuButton<String>(
                      tooltip: 'Change language',
                      onSelected: (code) => localeProv.setLanguage(code, syncBackend: auth.isAuthenticated),
                      itemBuilder: (_) => const <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(value: 'en', child: Text('English')),
                        PopupMenuItem<String>(value: 'roman_ur', child: Text('Roman Urdu')),
                        PopupMenuItem<String>(value: 'ur', child: Text('اردو')),
                      ],
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        decoration: BoxDecoration(
                          color: circleBg,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: borderClr),
                        ),
                        child: Center(
                          child: Text(
                            localeProv.code == 'ur'
                                ? 'اردو'
                                : (localeProv.code == 'roman_ur' ? 'UR' : 'EN'),
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: titleInk),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    _CircleActionButton(
                      icon: themeProv.isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                      tooltip: themeProv.isDark ? 'Light mode' : 'Dark mode',
                      bg: circleBg,
                      border: borderClr,
                      iconColor: themeProv.isDark ? AppTheme.amberWarm : titleInk,
                      size: 36,
                      onTap: () => themeProv.toggleDarkMode(!themeProv.isDark),
                    ),
                    const SizedBox(width: 5),
                    Badge(
                      isLabelVisible: context.watch<CustomerPrefsProvider>().unreadNotifications > 0,
                      backgroundColor: AppTheme.crimsonPrice,
                      label: Text(
                        '${context.watch<CustomerPrefsProvider>().unreadNotifications}',
                        style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800),
                      ),
                      child: _CircleActionButton(
                        icon: Icons.notifications_rounded,
                        tooltip: 'Notifications',
                        bg: circleBg,
                        border: borderClr,
                        iconColor: titleInk,
                        size: 36,
                        onTap: () => context.push('/notifications'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Prominent Solid Burgundy Shopping Cart Button (replaced bag icon)
                    Badge(
                      isLabelVisible: cart.itemCount > 0,
                      backgroundColor: AppTheme.amberWarm,
                      textColor: AppTheme.espresso,
                      label: Text(
                        '${cart.itemCount}',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900),
                      ),
                      child: InkWell(
                        onTap: () => context.push('/cart'),
                        borderRadius: BorderRadius.circular(99),
                        child: Container(
                          height: 44,
                          width: 44,
                          decoration: BoxDecoration(
                            color: AppTheme.saffron,
                            shape: BoxShape.circle,
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: AppTheme.saffron.withValues(alpha: 0.35),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Icon(Icons.shopping_cart_rounded, size: 22, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Connected Table Pill (only when QR scanned)
              if (cart.tableNumber != null) ...<Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppTheme.herb.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: AppTheme.herb.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.table_restaurant_rounded, color: AppTheme.herb, size: 17),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${s.dineIn} · Table ${cart.tableNumber} connected',
                          style: TextStyle(
                            color: isDark ? const Color(0xFF92D5AD) : AppTheme.herb,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => cart.clearTableQr(),
                        child: Text(
                          s.remove,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: titleInk),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // 2. Pill Search Bar
              InkWell(
                onTap: () => context.go('/menu'),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: circleBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: borderClr),
                    boxShadow: AppTheme.softShadow(isDark),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.search_rounded, color: mutedInk, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.searchHint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: isDark ? const Color(0xFF9D9197) : const Color(0xFF8B848E), fontSize: 14),
                        ),
                      ),
                      Icon(Icons.tune_rounded, color: subInk, size: 19),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // 3. Permanent Admin-Managed Hero Banner Carousel (live Cloudinary posters + built-in Bistro posters)
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      PageView.builder(
                        controller: _promoCtrl,
                        itemCount: banners.length,
                        onPageChanged: (i) => setState(() => _promoIdx = i),
                        itemBuilder: (_, idx) => _HeroPosterCard(
                          banner: banners[idx],
                          onTap: () => _handleBannerTap(banners[idx]),
                        ),
                      ),
                      if (banners.length > 1)
                        Positioned(
                          right: 12,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List<Widget>.generate(
                                banners.length,
                                (i) => AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                                  height: 5,
                                  width: _promoIdx == i ? 18 : 5,
                                  decoration: BoxDecoration(
                                    color: _promoIdx == i
                                        ? AppTheme.amberWarm
                                        : Colors.white.withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // 3b. Single Admin-Managed Homepage Promo Video (1 active video at a time)
              if (_promoVideo != null) ...<Widget>[
                PromoVideoCard(video: _promoVideo!),
                const SizedBox(height: 18),
              ],

              // 3c. High-Visibility Exclusive Deals Carousel (promoted right near top!)
              if (_deals.isNotEmpty) ...<Widget>[
                _SectionHeader(
                  title: 'Exclusive Deals',
                  actionLabel: '${_deals.length} live',
                  titleInk: titleInk,
                  actionColor: AppTheme.herb,
                  onAction: () => context.go('/menu'),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 238,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _deals.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, idx) {
                      final deal = _deals[idx];
                      return _DealCarouselCard(
                        deal: deal,
                        onAdd: () {
                          var added = 0;
                          for (final dItem in deal.items) {
                            final matches = allItems.where((m) => m.id == dItem.menuItemId);
                            if (matches.isNotEmpty) {
                              if (cart.addItem(
                                matches.first,
                                quantity: dItem.quantity,
                                notes: 'Deal: ${deal.title}',
                              )) {
                                added++;
                              }
                            }
                          }
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text(
                                  added > 0
                                      ? 'Added "${deal.title}" ($added item${added > 1 ? 's' : ''}) to cart!'
                                      : 'Some deal items are currently out of stock.',
                                ),
                                action: added > 0
                                    ? SnackBarAction(
                                        label: 'Cart',
                                        textColor: AppTheme.amberWarm,
                                        onPressed: () => context.push('/cart'),
                                      )
                                    : null,
                              ),
                            );
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // 3d. Customer Favorites Row (heart-saved dishes)
              Builder(builder: (ctx) {
                final favIds = ctx.watch<CustomerPrefsProvider>().favoriteIds;
                final favItems = allItems.where((i) => favIds.contains(i.id)).toList();
                if (favItems.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _SectionHeader(
                      title: 'Your Favorites',
                      actionLabel: '${favItems.length} saved',
                      titleInk: titleInk,
                      actionColor: AppTheme.crimsonPrice,
                      onAction: () => context.go('/menu'),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 224,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: favItems.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, idx) => SizedBox(
                          width: 168,
                          child: FoodCard(item: favItems[idx]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                );
              }),

              // 4. Modern Tinted Quick Action Cards
              Row(
                children: <Widget>[
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.auto_awesome_rounded,
                      label: 'AI Host',
                      caption: 'Voice & chat',
                      color: AppTheme.saffron,
                      bg: circleBg,
                      border: borderClr,
                      textColor: titleInk,
                      onTap: () => context.go('/assistant'),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.qr_code_scanner_rounded,
                      label: 'Scan QR',
                      caption: 'Table mode',
                      color: AppTheme.herb,
                      bg: circleBg,
                      border: borderClr,
                      textColor: titleInk,
                      onTap: () => context.push('/qr-scan'),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.view_in_ar_rounded,
                      label: '3D / AR',
                      caption: 'Live preview',
                      color: const Color(0xFFB86B0A),
                      bg: circleBg,
                      border: borderClr,
                      textColor: titleInk,
                      onTap: () {
                        if (arItems.isNotEmpty) {
                          context.push('/ar-view', extra: arItems.first);
                        } else {
                          context.go('/menu');
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.receipt_long_rounded,
                      label: 'Orders',
                      caption: 'Track live',
                      color: AppTheme.crimsonPrice,
                      bg: circleBg,
                      border: borderClr,
                      textColor: titleInk,
                      onTap: () => context.go('/orders'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),

              // 5. Explore Categories Visual Strip
              if (menu.categories.isNotEmpty) ...<Widget>[
                _SectionHeader(
                  title: 'Browse by Category',
                  actionLabel: 'All categories',
                  titleInk: titleInk,
                  actionColor: subInk,
                  onAction: () => context.push('/categories'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 120,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: menu.categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, idx) {
                      final cat = menu.categories[idx];
                      final count = allItems.where((i) => i.categoryId == cat.id).length;
                      final fallbackAsset = cat.fallbackAsset;
                      final firstDishImg = allItems.where((i) => i.categoryId == cat.id).firstOrNull?.imageUrl;
                      return InkWell(
                        onTap: () => context.go('/menu?category=${cat.id}'),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          width: 96,
                          decoration: BoxDecoration(
                            color: circleBg,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: borderClr),
                            boxShadow: AppTheme.softShadow(isDark),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: <Widget>[
                              SizedBox(
                                height: 70,
                                width: double.infinity,
                                child: cat.imageUrl != null
                                    ? Image.network(
                                        cat.imageUrl!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => fallbackAsset != null
                                            ? Image.asset(fallbackAsset, fit: BoxFit.cover)
                                            : Container(
                                                color: isDark ? AppTheme.darkContainer : AppTheme.sandSoft,
                                                child: Icon(_categoryIcon(cat.name), color: AppTheme.saffron),
                                              ),
                                      )
                                    : fallbackAsset != null
                                        ? Image.asset(fallbackAsset, fit: BoxFit.cover)
                                        : (firstDishImg != null
                                            ? DishImage(url: firstDishImg, fit: BoxFit.cover)
                                            : Container(
                                                color: isDark ? AppTheme.darkContainer : AppTheme.sandSoft,
                                                child: Icon(_categoryIcon(cat.name), color: AppTheme.saffron),
                                              )),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: <Widget>[
                                      Text(
                                        cat.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 10.8, fontWeight: FontWeight.w800, color: titleInk),
                                      ),
                                      Text(
                                        '$count dish${count == 1 ? '' : 'es'}',
                                        style: TextStyle(fontSize: 9.2, color: mutedInk),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // 6. Chef's Tandoor Picks Carousel
              if (featured.isNotEmpty) ...<Widget>[
                _SectionHeader(
                  title: "Chef's Tandoor Picks",
                  actionLabel: 'See all',
                  titleInk: titleInk,
                  actionColor: subInk,
                  onAction: () => context.go('/menu'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 198,
                  child: PageView.builder(
                    controller: _featuredCtrl,
                    padEnds: false,
                    itemCount: featured.length,
                    onPageChanged: (i) => setState(() => _featuredIdx = i),
                    itemBuilder: (_, idx) {
                      final dish = featured[idx];
                      return Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: GestureDetector(
                          onTap: () => context.push('/menu/${dish.id}'),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: Stack(
                              fit: StackFit.expand,
                              children: <Widget>[
                                DishImage(url: dish.imageUrl, fit: BoxFit.cover),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: <Color>[
                                        Colors.black.withValues(alpha: 0.08),
                                        Colors.black.withValues(alpha: 0.80),
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 12,
                                  left: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: dish.hasArModel ? AppTheme.herb : AppTheme.amberWarm,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      dish.hasArModel ? '3D / AR View' : 'House Signature',
                                      style: TextStyle(
                                        color: dish.hasArModel ? Colors.white : AppTheme.espresso,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 12,
                                  right: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.62),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        const Icon(Icons.schedule_rounded, color: AppTheme.amberWarm, size: 12),
                                        const SizedBox(width: 3),
                                        Text(
                                          '${dish.prepTimeMinutes}m',
                                          style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: 14,
                                  right: 14,
                                  bottom: 14,
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: <Widget>[
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            Text(
                                              dish.name,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 18,
                                                fontWeight: FontWeight.w800,
                                                height: 1.15,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${dish.prepTimeMinutes} mins · ${dish.categoryName ?? 'Freshly made'}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(color: Color(0xFFE5DCD5), fontSize: 11.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: AppTheme.saffron,
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          AppFormatters.formatPkr(dish.price),
                                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List<Widget>.generate(
                    featured.length,
                    (i) => AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      height: 5,
                      width: _featuredIdx == i ? 22 : 6,
                      decoration: BoxDecoration(
                        color: _featuredIdx == i ? (isDark ? AppTheme.darkPrimary : AppTheme.saffron) : borderClr,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
              ],

              // 7. On Sale Section (live admin percentage sales with strikethrough old prices!)
              if (saleItems.isNotEmpty) ...<Widget>[
                _SectionHeader(
                  title: 'On Sale · Limited Time',
                  actionLabel: 'See all',
                  titleInk: titleInk,
                  actionColor: AppTheme.crimsonPrice,
                  onAction: () => context.go('/menu'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 212,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: saleItems.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, idx) => _MiniDishCard(
                      item: saleItems[idx],
                      badgeText: '-${saleItems[idx].salePercent.round()}%',
                      badgeColor: AppTheme.crimsonPrice,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // 9. Live Offers & Vouchers Carousel (all active vouchers)
              if (_vouchers.isNotEmpty) ...<Widget>[
                _SectionHeader(
                  title: 'Offers & Vouchers',
                  actionLabel: 'Copy & save',
                  titleInk: titleInk,
                  actionColor: AppTheme.herb,
                  onAction: () => context.push('/cart'),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 92,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _vouchers.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, idx) {
                      final voucher = _vouchers[idx];
                      final bg = idx.isEven ? AppTheme.herb : const Color(0xFF4A1828);
                      return Container(
                        width: 286,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: AppTheme.softShadow(isDark),
                        ),
                        child: Row(
                          children: <Widget>[
                            Container(
                              height: 44,
                              width: 44,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.confirmation_number_rounded, color: AppTheme.amberWarm, size: 22),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Text(
                                    voucher.badgeLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Code: ${voucher.code}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: AppTheme.amberWarm, fontSize: 11.5, fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    voucher.description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Color(0xFFE5ECE8), fontSize: 10.5),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: bg,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: voucher.code));
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Code ${voucher.code} copied — paste in your Cart!')),
                                  );
                                }
                              },
                              child: const Text('Copy', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // 8. Budget Bites (Under Rs. 600)
              if (budgetBites.isNotEmpty) ...<Widget>[
                _SectionHeader(
                  title: 'Value Picks · Under Rs. 600',
                  actionLabel: 'View all',
                  titleInk: titleInk,
                  actionColor: subInk,
                  onAction: () => context.go('/menu'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 196,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: budgetBites.take(8).length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, idx) => _MiniDishCard(item: budgetBites[idx]),
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // 9. Quick Prep Section
              if (quickPrep.isNotEmpty) ...<Widget>[
                _SectionHeader(
                  title: 'Ready Fast · 15 mins or less',
                  actionLabel: 'Browse',
                  titleInk: titleInk,
                  actionColor: subInk,
                  onAction: () => context.go('/menu'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 196,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: quickPrep.take(8).length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, idx) => _MiniDishCard(item: quickPrep[idx], badgeText: '${quickPrep[idx].prepTimeMinutes}m'),
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // 10. AI Host Interactive Promo Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[Color(0xFF681C32), Color(0xFF2D101B)],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: AppTheme.softShadow(isDark),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          height: 48,
                          width: 48,
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppTheme.amberWarm, width: 1.8),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: AppTheme.amberWarm.withValues(alpha: 0.35),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: Image.asset(
                              'assets/images/orderyar_mascot.jpg',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Not sure what to order?',
                                style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                'Ask our AI Host in English, Urdu, or Roman Urdu',
                                style: TextStyle(color: Color(0xFFF2DFDF), fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <String>[
                        'Dinner under Rs. 1500',
                        'Spicy BBQ platter',
                        'Burger & cold drink',
                      ]
                          .map(
                            (prompt) => InkWell(
                              onTap: () => context.go('/assistant'),
                              borderRadius: BorderRadius.circular(99),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                                ),
                                child: Text(
                                  prompt,
                                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppTheme.saffron,
                        ),
                        onPressed: () => context.go('/assistant'),
                        icon: const Icon(Icons.mic_rounded, size: 18),
                        label: const Text('Start Voice or Text Chat'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // 11. 3D / AR Spotlight (when any dish has an AR model)
              if (arItems.isNotEmpty) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: circleBg,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: borderClr),
                    boxShadow: AppTheme.softShadow(isDark),
                  ),
                  child: Row(
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          height: 76,
                          width: 76,
                          child: DishImage(url: arItems.first.imageUrl, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Row(
                              children: <Widget>[
                                Icon(Icons.view_in_ar_rounded, size: 14, color: AppTheme.herb),
                                SizedBox(width: 4),
                                Text(
                                  '3D / AR SPOTLIGHT',
                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppTheme.herb),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              arItems.first.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: titleInk),
                            ),
                            Text(
                              'Spin, zoom & preview before ordering',
                              style: TextStyle(fontSize: 11.5, color: mutedInk),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => context.push('/ar-view', extra: arItems.first),
                        child: const Text('Open 3D', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // 12. Popular Tonight (Full 2-Column Grid — up to 12 dishes)
              _SectionHeader(
                title: 'Popular Tonight',
                actionLabel: 'Full menu',
                titleInk: titleInk,
                actionColor: subInk,
                onAction: () => context.go('/menu'),
              ),
              const SizedBox(height: 12),
              if (menu.loading && allItems.isEmpty)
                SizedBox(height: 220, child: LoadingView(message: s.loading))
              else if (menu.error != null && allItems.isEmpty)
                ErrorStateView(message: menu.error!, onRetry: () => menu.loadMenu())
              else if (popularGrid.isEmpty)
                const EmptyStateView(
                  icon: Icons.restaurant_menu_rounded,
                  title: 'Menu is refreshing',
                  subtitle: 'Pull down to refresh today’s fresh menu!',
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: popularGrid.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.72,
                  ),
                  itemBuilder: (_, idx) => FoodCard(item: popularGrid[idx]),
                ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => context.go('/menu'),
                  icon: const Icon(Icons.restaurant_menu_rounded, size: 18),
                  label: Text('Browse Full Menu (${allItems.length} Dishes)'),
                ),
              ),
              const SizedBox(height: 22),

              // 13. Late Night Craving & Brand Showcase (uses posters #4 & #2)
              Row(
                children: <Widget>[
                  Expanded(
                    child: InkWell(
                      onTap: () => context.go('/menu'),
                      borderRadius: BorderRadius.circular(20),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: const AspectRatio(
                          aspectRatio: 1.0,
                          child: Image(
                            image: AssetImage('assets/posters/promo_late_night.jpg'),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () => context.go('/assistant'),
                      borderRadius: BorderRadius.circular(20),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: const AspectRatio(
                          aspectRatio: 1.0,
                          child: Image(
                            image: AssetImage('assets/posters/promo_brand.jpg'),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),

              // 14. Bistro Promise Trust Footer
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: circleBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderClr),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'The Orderyar Promise',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: titleInk),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _PromiseItem(
                            icon: Icons.verified_outlined,
                            label: 'Live Verified\nPricing',
                            color: AppTheme.herb,
                            textColor: mutedInk,
                          ),
                        ),
                        Expanded(
                          child: _PromiseItem(
                            icon: Icons.receipt_long_outlined,
                            label: 'Instant Digital\nReceipts',
                            color: AppTheme.saffron,
                            textColor: mutedInk,
                          ),
                        ),
                        Expanded(
                          child: _PromiseItem(
                            icon: Icons.delivery_dining_rounded,
                            label: 'Dine-In, Pickup\n& Delivery',
                            color: const Color(0xFFC47A12),
                            textColor: mutedInk,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroPosterCard extends StatelessWidget {
  const _HeroPosterCard({required this.banner, required this.onTap});

  final HeroBanner banner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasText = !banner.hideTextOverlay &&
        ((banner.badgeText?.isNotEmpty ?? false) ||
            (banner.title?.isNotEmpty ?? false) ||
            (banner.subtitle?.isNotEmpty ?? false) ||
            (banner.ctaLabel?.isNotEmpty ?? false));

    return InkWell(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          banner.isAsset
              ? Image.asset(
                  banner.imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(color: AppTheme.saffron),
                )
              : DishImage(url: banner.imageUrl, fit: BoxFit.cover),
          if (hasText) ...<Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: <Color>[
                    Colors.black.withValues(alpha: 0.78),
                    Colors.black.withValues(alpha: 0.35),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            Positioned(
              left: 18,
              top: 16,
              bottom: 16,
              right: 92,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (banner.badgeText != null && banner.badgeText!.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppTheme.amberWarm,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        banner.badgeText!.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.espresso,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  if (banner.title != null && banner.title!.isNotEmpty)
                    Text(
                      banner.title!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        height: 1.12,
                      ),
                    ),
                  if (banner.subtitle != null && banner.subtitle!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      banner.subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFFEBE2DF), fontSize: 11.2, height: 1.25),
                    ),
                  ],
                  if (banner.ctaLabel != null && banner.ctaLabel!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 9),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        banner.ctaLabel!,
                        style: const TextStyle(
                          color: AppTheme.saffron,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.titleInk,
    required this.actionColor,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final Color titleInk;
  final Color actionColor;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: titleInk),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: onAction,
          child: Text(
            actionLabel,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: actionColor),
          ),
        ),
      ],
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.caption,
    required this.color,
    required this.bg,
    required this.border,
    required this.textColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String caption;
  final Color color;
  final Color bg;
  final Color border;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              color.withValues(alpha: isDark ? 0.22 : 0.11),
              bg,
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: isDark ? 0.40 : 0.22)),
          boxShadow: AppTheme.softShadow(isDark),
        ),
        child: Column(
          children: <Widget>[
            Container(
              height: 40,
              width: 40,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(13),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: color.withValues(alpha: 0.30),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Icon(icon, size: 19, color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w800, color: textColor),
            ),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.2,
                fontWeight: FontWeight.w600,
                color: isDark ? AppTheme.darkMuted : AppTheme.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniDishCard extends StatelessWidget {
  const _MiniDishCard({required this.item, this.badgeText, this.badgeColor});

  final MenuItem item;
  final String? badgeText;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () => context.push('/menu/${item.id}'),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 152,
        decoration: BoxDecoration(
          color: isDark ? AppTheme.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.sandBorder),
          boxShadow: AppTheme.softShadow(isDark),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: 106,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  DishImage(url: item.imageUrl, fit: BoxFit.cover),
                  if (badgeText != null)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: badgeColor ?? Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          badgeText!,
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? AppTheme.darkText : AppTheme.espresso,
                        height: 1.15,
                      ),
                    ),
                    const Spacer(),
                    if (item.isOnSale)
                      Text(
                        AppFormatters.formatPkr(item.price),
                        style: TextStyle(
                          fontSize: 10.5,
                          decoration: TextDecoration.lineThrough,
                          color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                        ),
                      ),
                    Text(
                      AppFormatters.formatPkr(item.displayPrice),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: isDark ? AppTheme.amberWarm : AppTheme.crimsonPrice,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DealCarouselCard extends StatelessWidget {
  const _DealCarouselCard({required this.deal, required this.onAdd});

  final DealModel deal;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final itemsSummary = deal.items.map((e) => '${e.quantity}× ${e.name}').join(' + ');

    return Container(
      width: 268,
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.sandBorder),
        boxShadow: AppTheme.softShadow(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            height: 112,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                deal.imageUrl != null && deal.imageUrl!.isNotEmpty
                    ? DishImage(url: deal.imageUrl!, fit: BoxFit.cover)
                    : Image.asset('assets/posters/promo_late_night.jpg', fit: BoxFit.cover),
                if (deal.savingsPercent > 0)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppTheme.amberWarm,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        'SAVE ${deal.savingsPercent.round()}%',
                        style: const TextStyle(
                          color: AppTheme.espresso,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    deal.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: isDark ? AppTheme.darkText : AppTheme.espresso,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    itemsSummary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                      height: 1.2,
                    ),
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (deal.originalPrice > deal.dealPrice)
                            Text(
                              AppFormatters.formatPkr(deal.originalPrice),
                              style: TextStyle(
                                fontSize: 10.5,
                                decoration: TextDecoration.lineThrough,
                                color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                              ),
                            ),
                          Text(
                            AppFormatters.formatPkr(deal.dealPrice),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: isDark ? AppTheme.amberWarm : AppTheme.crimsonPrice,
                            ),
                          ),
                        ],
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: onAdd,
                        child: const Text('Add Deal', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PromiseItem extends StatelessWidget {
  const _PromiseItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.textColor,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Icon(icon, size: 22, color: color),
        const SizedBox(height: 5),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: textColor, height: 1.25),
        ),
      ],
    );
  }
}

class _CircleActionButton extends StatelessWidget {
  const _CircleActionButton({
    required this.icon,
    required this.tooltip,
    required this.bg,
    required this.border,
    required this.iconColor,
    required this.onTap,
    this.size = 44,
  });

  final IconData icon;
  final String tooltip;
  final Color bg;
  final Color border;
  final Color iconColor;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          height: size,
          width: size,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(color: border),
          ),
          child: Icon(icon, size: size * 0.48, color: iconColor),
        ),
      ),
    );
  }
}
