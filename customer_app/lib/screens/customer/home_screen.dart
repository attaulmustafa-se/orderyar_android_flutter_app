import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// Stitch-faithful Orderyar Bistro Home Screen (Light & Warm Dark Mode).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PageController _featuredCtrl = PageController(viewportFraction: 0.86);
  int _featuredIdx = 0;
  List<VoucherModel> _vouchers = const <VoucherModel>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final menu = context.read<MenuProvider>();
      if (menu.items.isEmpty && !menu.loading) menu.loadMenu();
      _loadVouchers();
    });
  }

  @override
  void dispose() {
    _featuredCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadVouchers() async {
    try {
      final list = await context.read<VoucherService>().fetchAvailable();
      if (mounted) setState(() => _vouchers = list);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final menu = context.watch<MenuProvider>();
    final cart = context.watch<CartProvider>();
    final s = context.watch<LocaleProvider>().strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final firstName = auth.user?.name.split(' ').first ?? 'Guest';

    final bestsellers = menu.items.where((i) => i.tags.contains('bestseller')).toList();
    final featured = (bestsellers.isNotEmpty ? bestsellers : menu.items).take(6).toList();
    final topVoucher = _vouchers.isNotEmpty ? _vouchers.first : null;

    final circleBg = isDark ? AppTheme.darkSurface : Colors.white;
    final borderClr = isDark ? AppTheme.darkBorder : AppTheme.sandBorder;
    final titleInk = isDark ? AppTheme.darkText : AppTheme.espresso;
    final subInk = isDark ? AppTheme.darkPrimary : AppTheme.crimsonPrice;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppTheme.saffron,
          onRefresh: () async {
            await Future.wait<void>(<Future<void>>[
              menu.loadMenu(),
              _loadVouchers(),
            ]);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 106),
            children: <Widget>[
              // Stitch Header: Eyebrow + "Salam, <Name>" + Circular QR & Cart buttons
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              isDark ? Icons.nightlight_round : Icons.location_on_outlined,
                              size: 13,
                              color: subInk,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                cart.tableNumber != null
                                    ? 'Orderyar Bistro · Table ${cart.tableNumber}'
                                    : (isDark ? 'Evening Dining · Islamabad' : 'Orderyar Bistro · Islamabad'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: subInk,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Salam, $firstName',
                          style: TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: titleInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _CircleActionButton(
                    icon: Icons.qr_code_scanner_rounded,
                    tooltip: s.scanQr,
                    bg: circleBg,
                    border: borderClr,
                    iconColor: titleInk,
                    onTap: () => context.push('/qr-scan'),
                  ),
                  const SizedBox(width: 8),
                  Badge(
                    isLabelVisible: cart.itemCount > 0,
                    backgroundColor: AppTheme.saffron,
                    label: Text('${cart.itemCount}', style: const TextStyle(color: Colors.white, fontSize: 10)),
                    child: _CircleActionButton(
                      icon: Icons.shopping_bag_outlined,
                      tooltip: s.cart,
                      bg: circleBg,
                      border: borderClr,
                      iconColor: titleInk,
                      onTap: () => context.push('/cart'),
                    ),
                  ),
                ],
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
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? AppTheme.darkText : AppTheme.espresso,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Pill Search Bar with trailing tune icon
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
                      Icon(Icons.search_rounded, color: isDark ? AppTheme.darkMuted : AppTheme.muted, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.searchHint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isDark ? const Color(0xFF9D9197) : const Color(0xFF8B848E),
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Icon(Icons.tune_rounded, color: subInk, size: 19),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Chef's Tandoor Picks Carousel
              if (featured.isNotEmpty) ...<Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      "Chef's Tandoor Picks",
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: titleInk),
                    ),
                    GestureDetector(
                      onTap: () => context.go('/menu'),
                      child: Text(
                        'See all',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: subInk),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 196,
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
                                      color: Colors.black.withValues(alpha: 0.60),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        const Icon(Icons.star_rounded, color: AppTheme.amberWarm, size: 13),
                                        const SizedBox(width: 2),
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
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12.5,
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
                        color: _featuredIdx == i
                            ? (isDark ? AppTheme.darkPrimary : AppTheme.saffron)
                            : borderClr,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
              ],

              // Stitch Herb Green Voucher Banner Card
              if (topVoucher != null) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.herb,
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              topVoucher.badgeLabel,
                              style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Use code ${topVoucher.code} · ${topVoucher.description}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xFFDDF3E5), fontSize: 11.5, height: 1.25),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppTheme.herb,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: topVoucher.code));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Code ${topVoucher.code} copied — paste in your Cart!')),
                            );
                          }
                        },
                        child: const Text('Copy', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
              ],

              // Pill Category Chips
              if (menu.categories.isNotEmpty) ...<Widget>[
                SizedBox(
                  height: 38,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: const Text('All'),
                          selected: true,
                          selectedColor: AppTheme.saffron,
                          showCheckmark: false,
                          labelStyle: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                          onSelected: (_) => context.go('/menu'),
                        ),
                      ),
                      ...menu.categories.map(
                        (cat) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            label: Text(cat.name),
                            backgroundColor: circleBg,
                            side: BorderSide(color: borderClr),
                            labelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: titleInk),
                            onPressed: () => context.go('/menu?category=${cat.id}'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // Popular Tonight 2-Column Grid
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'Popular Tonight',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: titleInk),
                  ),
                  GestureDetector(
                    onTap: () => context.go('/menu'),
                    child: Text(
                      'Full menu',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: isDark ? AppTheme.darkMuted : AppTheme.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (menu.loading && menu.items.isEmpty)
                SizedBox(height: 220, child: LoadingView(message: s.loading))
              else if (menu.error != null && menu.items.isEmpty)
                ErrorStateView(message: menu.error!, onRetry: () => menu.loadMenu())
              else if (featured.isEmpty)
                const EmptyStateView(
                  icon: Icons.restaurant_menu_rounded,
                  title: 'Menu is refreshing',
                  subtitle: 'Pull down to refresh today’s fresh menu!',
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
      ),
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
  });

  final IconData icon;
  final String tooltip;
  final Color bg;
  final Color border;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          height: 44,
          width: 44,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(color: border),
          ),
          child: Icon(icon, size: 20, color: iconColor),
        ),
      ),
    );
  }
}
