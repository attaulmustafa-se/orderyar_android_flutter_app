import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/voucher_qr.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/locale_provider.dart';
import '../../providers/menu_provider.dart';
import '../../services/feature_services.dart';
import '../../widgets/common/dish_image.dart';
import '../../widgets/common/state_views.dart';
import '../../widgets/menu/food_card.dart';

/// Redesigned Customer Home Screen with live menu, vouchers, QR shortcut, and multilingual AI Voice CTA.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PageController _featuredCtrl = PageController(viewportFraction: 0.88);
  int _featuredIdx = 0;
  List<VoucherModel> _vouchers = const <VoucherModel>[];

  @override
  void dispose() {
    _featuredCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final menu = context.read<MenuProvider>();
      if (menu.items.isEmpty && !menu.loading) {
        menu.loadMenu();
      }
      _loadVouchers();
    });
  }

  Future<void> _loadVouchers() async {
    try {
      final list = await context.read<VoucherService>().fetchAvailable();
      if (mounted) setState(() => _vouchers = list);
    } catch (_) {
      // Non-blocking decorative strip when offline
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final menu = context.watch<MenuProvider>();
    final cart = context.watch<CartProvider>();
    final s = context.watch<LocaleProvider>().strings;
    final firstName = auth.user?.name.split(' ').first ?? 'Guest';

    final bestsellers = menu.items.where((i) => i.tags.contains('bestseller')).toList();
    final featured = (bestsellers.isNotEmpty ? bestsellers : menu.items).take(6).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Salam, $firstName',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.muted),
            ),
            const Text(
              'Orderyar Bistro',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: s.scanQr,
            onPressed: () => context.push('/qr-scan'),
            icon: const Icon(Icons.qr_code_scanner_rounded),
          ),
          IconButton(
            tooltip: s.cart,
            onPressed: () => context.push('/cart'),
            icon: Badge(
              isLabelVisible: cart.itemCount > 0,
              backgroundColor: AppTheme.saffron,
              label: Text('${cart.itemCount}'),
              child: const Icon(Icons.shopping_bag_outlined),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: AppTheme.saffron,
        onRefresh: () async {
          await Future.wait<void>(<Future<void>>[
            menu.loadMenu(),
            _loadVouchers(),
          ]);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            if (cart.tableNumber != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.herbSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.herb.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.table_restaurant_rounded, color: AppTheme.herb, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${s.dineIn} · Table ${cart.tableNumber} connected',
                        style: const TextStyle(color: AppTheme.herb, fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                    ),
                    TextButton(
                      onPressed: () => cart.clearTableQr(),
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      child: Text(s.remove, style: const TextStyle(fontSize: 11.5)),
                    ),
                  ],
                ),
              ),

            // Quick Search Shortcut
            InkWell(
              onTap: () => context.go('/menu'),
              borderRadius: BorderRadius.circular(16),
              child: Builder(
                builder: (ctx) {
                  final dark = Theme.of(ctx).brightness == Brightness.dark;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: dark ? AppTheme.darkSurface : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: dark ? AppTheme.darkBorder : AppTheme.sandBorder),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.search_rounded, color: dark ? AppTheme.darkMuted : AppTheme.muted, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.searchHint,
                            style: TextStyle(color: dark ? const Color(0xFF8B7F75) : const Color(0xFF9A8E83), fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),

            // Multilingual Voice + AI Hero Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.espresso,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.saffron.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.auto_awesome_rounded, color: AppTheme.goldAccent, size: 14),
                        SizedBox(width: 5),
                        Text(
                          'Gemini AI · Urdu / Roman Urdu / EN',
                          style: TextStyle(color: AppTheme.goldAccent, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.askAiBanner,
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, height: 1.15),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.askAiSubtitle,
                    style: const TextStyle(color: Color(0xFFCFC4B7), fontSize: 12.5, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      ElevatedButton.icon(
                        onPressed: () => context.go('/assistant'),
                        icon: const Icon(Icons.mic_rounded, size: 16),
                        label: Text(s.navAi),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                        ),
                        onPressed: () => context.push('/qr-scan'),
                        icon: const Icon(Icons.qr_code_scanner_rounded, size: 16),
                        label: Text(s.scanQr),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Available Vouchers Strip
            if (_vouchers.isNotEmpty) ...<Widget>[
              const SizedBox(height: 20),
              Text(
                s.vouchers,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 76,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _vouchers.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, idx) {
                    final v = _vouchers[idx];
                    return Container(
                      width: 215,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.saffron.withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              const Icon(Icons.local_offer_rounded, size: 14, color: AppTheme.saffron),
                              const SizedBox(width: 5),
                              Text(
                                v.code,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: AppTheme.saffron),
                              ),
                              const Spacer(),
                              Text(
                                v.badgeLabel,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 10, color: AppTheme.herb),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            v.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 20),

            // Categories
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(s.categories, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                TextButton(onPressed: () => context.go('/menu'), child: Text(s.viewAll)),
              ],
            ),
            const SizedBox(height: 6),
            if (menu.categories.isNotEmpty)
              SizedBox(
                height: 42,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: menu.categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final cat = menu.categories[idx];
                    return ActionChip(
                      label: Text(cat.name),
                      backgroundColor: Theme.of(context).brightness == Brightness.dark
                          ? AppTheme.darkSurface
                          : Colors.white,
                      side: BorderSide(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppTheme.darkBorder
                            : AppTheme.sandBorder,
                      ),
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppTheme.darkText
                            : AppTheme.espresso,
                      ),
                      onPressed: () => context.go('/menu?category=${cat.id}'),
                    );
                  },
                ),
              ),
            const SizedBox(height: 20),

            // Featured Items Horizontal Slider Carousel
            if (featured.isNotEmpty) ...<Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  const Text(
                    'Featured Dishes',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  TextButton(onPressed: () => context.go('/menu'), child: Text(s.viewAll)),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 178,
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
                              Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: <Color>[
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.78),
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
                                    color: AppTheme.saffron,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    dish.hasArModel ? '3D / AR READY' : 'FEATURED',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6,
                                    ),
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
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          Text(
                                            dish.categoryName ?? '',
                                            style: const TextStyle(
                                              color: Color(0xFFD9CFC5),
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        AppFormatters.formatPkr(dish.price),
                                        style: const TextStyle(
                                          color: AppTheme.espresso,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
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
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List<Widget>.generate(
                  featured.length,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 6,
                    width: _featuredIdx == i ? 20 : 6,
                    decoration: BoxDecoration(
                      color: _featuredIdx == i ? AppTheme.saffron : AppTheme.sandBorder,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Featured Dishes Grid
            Text(s.popular, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            if (menu.loading && menu.items.isEmpty)
              SizedBox(height: 220, child: LoadingView(message: s.loading))
            else if (menu.error != null && menu.items.isEmpty)
              ErrorStateView(message: menu.error!, onRetry: () => menu.loadMenu())
            else if (featured.isEmpty)
              const EmptyStateView(
                icon: Icons.restaurant_menu_rounded,
                title: 'Menu is empty',
                subtitle: 'Pull to refresh once dishes are available in MongoDB.',
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: featured.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.72,
                ),
                itemBuilder: (_, idx) => FoodCard(item: featured[idx]),
              ),
          ],
        ),
      ),
    );
  }
}
