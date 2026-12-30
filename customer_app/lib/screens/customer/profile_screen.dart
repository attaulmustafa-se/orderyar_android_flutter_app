import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/locale_provider.dart';
import '../../providers/orders_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/common/state_views.dart';

/// Customer Profile Screen with multilingual selector (English / اردو RTL / Roman Urdu) & QR shortcut.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final localeProvider = context.watch<LocaleProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final s = localeProvider.strings;
    final cartCount = context.watch<CartProvider>().itemCount;

    final appearanceCard = Card(
      child: SwitchListTile(
        secondary: Icon(
          themeProvider.isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
          color: AppTheme.saffron,
        ),
        title: const Text('Dark Mode', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        subtitle: Text(
          themeProvider.isDark ? 'Warm espresso dark theme active' : 'Classic warm cream theme active',
          style: const TextStyle(fontSize: 12),
        ),
        value: themeProvider.isDark,
        activeThumbColor: AppTheme.saffron,
        onChanged: (v) => themeProvider.toggleDarkMode(v),
      ),
    );

    final languageCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.translate_rounded, color: AppTheme.saffron, size: 20),
                const SizedBox(width: 8),
                Text(s.language, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const <ButtonSegment<String>>[
                ButtonSegment<String>(value: 'en', label: Text('English')),
                ButtonSegment<String>(value: 'roman_ur', label: Text('Roman Urdu')),
                ButtonSegment<String>(value: 'ur', label: Text('اردو')),
              ],
              selected: <String>{localeProvider.code},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  localeProvider.setLanguage(
                    selection.first,
                    syncBackend: auth.isAuthenticated,
                  );
                }
              },
            ),
          ],
        ),
      ),
    );

    if (!auth.isAuthenticated) {
      return Scaffold(
        appBar: AppBar(title: Text(s.navProfile)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            appearanceCard,
            const SizedBox(height: 12),
            languageCard,
            const SizedBox(height: 20),
            EmptyStateView(
              icon: Icons.person_outline_rounded,
              title: 'Sign in to Orderyar',
              subtitle: 'Manage your account, view past orders, and order with the AI Chef.',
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
      appBar: AppBar(title: Text(s.navProfile)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: <Widget>[
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppTheme.espresso,
                    child: Text(
                      user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                      style: const TextStyle(
                        color: AppTheme.goldAccent,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(user.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        Text(user.email, style: const TextStyle(color: AppTheme.muted, fontSize: 13)),
                        if (user.phone != null)
                          Text(user.phone!, style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          appearanceCard,
          const SizedBox(height: 14),
          languageCard,
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.qr_code_scanner_rounded, color: AppTheme.saffron),
                  title: Text(s.scanQr, style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/qr-scan'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.shopping_bag_outlined, color: AppTheme.saffron),
                  title: Text(s.cart, style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: Text('$cartCount'),
                  onTap: () => context.push('/cart'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined, color: AppTheme.saffron),
                  title: Text(s.myOrders, style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.go('/orders'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.auto_awesome_outlined, color: AppTheme.saffron),
                  title: Text(s.aiTitle, style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.go('/assistant'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_outlined, color: AppTheme.muted),
              title: const Text('Backend API Endpoint', style: TextStyle(fontSize: 13)),
              subtitle: Text(AppConfig.apiBaseUrl, style: const TextStyle(fontSize: 11.5)),
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              await auth.logout();
              if (context.mounted) {
                context.read<OrdersProvider>().clear();
                context.go('/login');
              }
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red.shade700,
              side: BorderSide(color: Colors.red.shade200),
            ),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: Text(s.signOut),
          ),
        ],
      ),
    );
  }
}
