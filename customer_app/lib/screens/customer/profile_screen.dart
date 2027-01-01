import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/customer_prefs_provider.dart';
import '../../providers/locale_provider.dart';
import '../../providers/orders_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/common/state_views.dart';

/// Stitch-styled Profile & Settings Screen with Edit Profile, 2-col quick tiles, Warm Dark Mode & Language pills.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _showAddressesSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Consumer<CustomerPrefsProvider>(
        builder: (ctx, prefs, _) {
          final addrs = prefs.addresses;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      const Text('Saved Addresses', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      TextButton.icon(
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add'),
                        onPressed: () async {
                          final labelCtrl = TextEditingController(text: 'Home');
                          final areaCtrl = TextEditingController();
                          final addrCtrl = TextEditingController();
                          final ok = await showDialog<bool>(
                            context: ctx,
                            builder: (dCtx) => AlertDialog(
                              title: const Text('Add Delivery Address'),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'Label (Home, Office...)')),
                                  const SizedBox(height: 8),
                                  TextField(controller: areaCtrl, decoration: const InputDecoration(labelText: 'Area / Sector (e.g. F-10)')),
                                  const SizedBox(height: 8),
                                  TextField(controller: addrCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Full Address')),
                                ],
                              ),
                              actions: <Widget>[
                                TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
                                ElevatedButton(onPressed: () => Navigator.pop(dCtx, true), child: const Text('Save')),
                              ],
                            ),
                          );
                          if (ok == true && addrCtrl.text.trim().length >= 3) {
                            await prefs.addAddress(
                              label: labelCtrl.text.trim().isEmpty ? 'Saved' : labelCtrl.text.trim(),
                              addressText: addrCtrl.text.trim(),
                              areaLabel: areaCtrl.text.trim().isEmpty ? null : areaCtrl.text.trim(),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (addrs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('No saved addresses yet. Add Home, Office, or Hostel for faster checkout!', style: TextStyle(color: AppTheme.muted, fontSize: 13)),
                    )
                  else
                    ...addrs.map(
                      (a) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          a.isDefault ? Icons.star_rounded : Icons.location_on_outlined,
                          color: a.isDefault ? AppTheme.amberWarm : AppTheme.saffron,
                        ),
                        title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text(a.addressText, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (!a.isDefault)
                              TextButton(
                                onPressed: () => prefs.setDefaultAddress(a.id),
                                child: const Text('Default', style: TextStyle(fontSize: 11)),
                              ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                              onPressed: () => prefs.deleteAddress(a.id),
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
    );
  }

  Future<void> _showEditProfileSheet(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final user = auth.user;
    if (user == null) return;
    final nameCtrl = TextEditingController(text: user.name);
    final phoneCtrl = TextEditingController(text: user.phone ?? '');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: isDark ? AppTheme.darkSurface : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        bool saving = false;
        String? localErr;
        return StatefulBuilder(
          builder: (ctx, setModalState) => Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              6,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Edit Profile',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: isDark ? AppTheme.darkText : AppTheme.espresso,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Full Name',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number',
                    hintText: '+92 3XX XXXXXXX',
                    prefixIcon: Icon(Icons.phone_outlined, size: 19),
                  ),
                ),
                if (localErr != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(localErr!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                ],
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final nextName = nameCtrl.text.trim();
                          if (nextName.isEmpty) {
                            setModalState(() => localErr = 'Please enter your name.');
                            return;
                          }
                          setModalState(() {
                            saving = true;
                            localErr = null;
                          });
                          final ok = await auth.updateProfile(
                            name: nextName,
                            phone: phoneCtrl.text.trim(),
                          );
                          if (!ctx.mounted) return;
                          if (ok) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Profile updated successfully!')),
                            );
                          } else {
                            setModalState(() {
                              saving = false;
                              localErr = auth.error ?? 'Could not update profile.';
                            });
                          }
                        },
                  child: saving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text('Save Changes'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final localeProvider = context.watch<LocaleProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final orders = context.watch<OrdersProvider>().orders;
    final s = localeProvider.strings;
    final cartCount = context.watch<CartProvider>().itemCount;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final cardBg = isDark ? AppTheme.darkSurface : Colors.white;
    final borderClr = isDark ? AppTheme.darkBorder : AppTheme.sandBorder;
    final ink = isDark ? AppTheme.darkText : AppTheme.espresso;
    final muted = isDark ? AppTheme.darkMuted : AppTheme.muted;

    final activeCount = orders.where((o) => o.status != 'Completed' && o.status != 'Cancelled').length;
    final pastCount = orders.where((o) => o.status == 'Completed').length;

    final appearanceCard = Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderClr),
        boxShadow: AppTheme.softShadow(isDark),
      ),
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        secondary: Container(
          height: 40,
          width: 40,
          decoration: const BoxDecoration(color: AppTheme.saffron, shape: BoxShape.circle),
          child: Icon(
            themeProvider.isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
            color: AppTheme.amberWarm,
            size: 20,
          ),
        ),
        title: Text('Warm Dark Mode', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink)),
        subtitle: Text(
          themeProvider.isDark ? 'Cozy evening dining palette active' : 'Switch to cozy evening dining palette',
          style: TextStyle(fontSize: 12, color: muted),
        ),
        value: themeProvider.isDark,
        activeThumbColor: AppTheme.saffron,
        onChanged: (v) => themeProvider.toggleDarkMode(v),
      ),
    );

    final languageCard = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderClr),
        boxShadow: AppTheme.softShadow(isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.translate_rounded, color: isDark ? AppTheme.darkPrimary : AppTheme.saffron, size: 20),
              const SizedBox(width: 8),
              Text(s.language, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <MapEntry<String, String>>[
              const MapEntry('en', 'English'),
              const MapEntry('roman_ur', 'Roman Urdu'),
              const MapEntry('ur', 'اردو RTL'),
            ].map((entry) {
              final selected = localeProvider.code == entry.key;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: entry.key == 'ur' ? 0 : 8),
                  child: InkWell(
                    onTap: () => localeProvider.setLanguage(entry.key, syncBackend: auth.isAuthenticated),
                    borderRadius: BorderRadius.circular(99),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppTheme.saffron
                            : (isDark ? AppTheme.darkContainer : AppTheme.sandSoft),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        entry.value,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : ink,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );

    if (!auth.isAuthenticated) {
      return Scaffold(
        appBar: AppBar(title: Text(s.navProfile)),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
          children: <Widget>[
            appearanceCard,
            const SizedBox(height: 12),
            languageCard,
            const SizedBox(height: 20),
            EmptyStateView(
              icon: Icons.person_outline_rounded,
              title: 'Sign in to Orderyar',
              subtitle: 'Manage your account, view past orders, and chat with your AI Host.',
              action: ElevatedButton(
                onPressed: () => context.push('/login'),
                child: Text(s.signIn),
              ),
            ),
          ],
        ),
      );
    }

    final user = auth.user!;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.navProfile),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.amberWarm,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Text(
                  'Valued Guest',
                  style: TextStyle(color: AppTheme.espresso, fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 108),
        children: <Widget>[
          // Avatar Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderClr),
              boxShadow: AppTheme.softShadow(isDark),
            ),
            child: Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppTheme.saffron,
                  child: Text(
                    user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(user.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
                      Text(user.email, style: TextStyle(color: muted, fontSize: 13)),
                      if (user.phone != null && user.phone!.isNotEmpty)
                        Text(user.phone!, style: TextStyle(color: muted, fontSize: 12)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit Profile',
                  onPressed: () => _showEditProfileSheet(context),
                  style: IconButton.styleFrom(
                    backgroundColor: isDark ? AppTheme.darkContainer : AppTheme.sandSoft,
                    foregroundColor: isDark ? AppTheme.darkPrimary : AppTheme.saffron,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 19),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 2-Column Quick Action Tiles (Stitch!)
          Row(
            children: <Widget>[
              Expanded(
                child: _QuickTile(
                  icon: Icons.qr_code_scanner_rounded,
                  iconBg: isDark ? AppTheme.darkContainer : AppTheme.sandSoft,
                  iconColor: isDark ? AppTheme.darkPrimary : AppTheme.saffron,
                  title: 'QR Scanner',
                  subtitle: 'Scan table code',
                  cardBg: cardBg,
                  borderClr: borderClr,
                  ink: ink,
                  muted: muted,
                  isDark: isDark,
                  onTap: () => context.push('/qr-scan'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickTile(
                  icon: Icons.receipt_long_rounded,
                  iconBg: isDark ? const Color(0xFF1F382B) : AppTheme.herbSoft,
                  iconColor: isDark ? const Color(0xFF92D5AD) : const Color(0xFF002112),
                  title: 'Orders',
                  subtitle: '$activeCount active · $pastCount past',
                  cardBg: cardBg,
                  borderClr: borderClr,
                  ink: ink,
                  muted: muted,
                  isDark: isDark,
                  onTap: () => context.go('/orders'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          appearanceCard,
          const SizedBox(height: 14),
          languageCard,
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderClr),
              boxShadow: AppTheme.softShadow(isDark),
            ),
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: Icon(Icons.shopping_cart_outlined, color: isDark ? AppTheme.darkPrimary : AppTheme.saffron),
                  title: Text(s.cart, style: TextStyle(fontWeight: FontWeight.w600, color: ink)),
                  trailing: Text('$cartCount', style: TextStyle(fontWeight: FontWeight.w700, color: muted)),
                  onTap: () => context.push('/cart'),
                ),
                Divider(height: 1, color: borderClr),
                ListTile(
                  leading: Icon(Icons.notifications_outlined, color: isDark ? AppTheme.darkPrimary : AppTheme.saffron),
                  title: Text('Notifications', style: TextStyle(fontWeight: FontWeight.w600, color: ink)),
                  trailing: Builder(builder: (c) {
                    final u = c.watch<CustomerPrefsProvider>().unreadNotifications;
                    return u > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: AppTheme.crimsonPrice, borderRadius: BorderRadius.circular(99)),
                            child: Text('$u new', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
                          )
                        : Icon(Icons.chevron_right_rounded, color: muted);
                  }),
                  onTap: () => context.push('/notifications'),
                ),
                Divider(height: 1, color: borderClr),
                ListTile(
                  leading: Icon(Icons.location_on_outlined, color: isDark ? AppTheme.darkPrimary : AppTheme.saffron),
                  title: Text('Saved Addresses', style: TextStyle(fontWeight: FontWeight.w600, color: ink)),
                  trailing: Builder(builder: (c) {
                    final cnt = c.watch<CustomerPrefsProvider>().addresses.length;
                    return Text('$cnt saved', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: muted));
                  }),
                  onTap: () => _showAddressesSheet(context),
                ),
                Divider(height: 1, color: borderClr),
                ListTile(
                  leading: Icon(Icons.favorite_outline_rounded, color: isDark ? AppTheme.darkPrimary : AppTheme.saffron),
                  title: Text('Favorite Dishes', style: TextStyle(fontWeight: FontWeight.w600, color: ink)),
                  trailing: Builder(builder: (c) {
                    final favs = c.watch<CustomerPrefsProvider>().favoriteIds.length;
                    return Text('$favs saved', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: muted));
                  }),
                  onTap: () => context.go('/'),
                ),
                Divider(height: 1, color: borderClr),
                ListTile(
                  leading: Icon(Icons.auto_awesome_outlined, color: isDark ? AppTheme.darkPrimary : AppTheme.saffron),
                  title: Text(s.aiTitle, style: TextStyle(fontWeight: FontWeight.w600, color: ink)),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => context.go('/assistant'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: () async {
              await auth.logout();
              if (context.mounted) {
                context.read<OrdersProvider>().clear();
                context.go('/login');
              }
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red.shade600,
              side: BorderSide(color: Colors.red.shade200),
            ),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: Text(s.signOut),
          ),
          const SizedBox(height: 20),
          // Clean consumer brand footer (ZERO technical jargon!)
          Column(
            children: <Widget>[
              Text('Orderyar Bistro', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 2),
              Text('Version 1.0.9 · Freshly Crafted', style: TextStyle(fontSize: 11.5, color: muted)),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.cardBg,
    required this.borderClr,
    required this.ink,
    required this.muted,
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Color cardBg;
  final Color borderClr;
  final Color ink;
  final Color muted;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderClr),
          boxShadow: AppTheme.softShadow(isDark),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              height: 40,
              width: 40,
              decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(height: 10),
            Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: ink)),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 11.5, color: muted)),
          ],
        ),
      ),
    );
  }
}
