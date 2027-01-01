import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/customer_prefs_provider.dart';
import '../../services/extra_services.dart';
import '../../widgets/common/state_views.dart';

/// In-app Notification Center displaying order tracking, marketing & loyalty updates.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotificationModel> _items = const <AppNotificationModel>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<NotificationService>().fetchMine();
      if (!mounted) return;
      final unread = list.where((n) => !n.isRead).length;
      context.read<CustomerPrefsProvider>().setUnreadCount(unread);
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = DioClient.extractErrorMessage(err);
        _loading = false;
      });
    }
  }

  Future<void> _markAllRead() async {
    try {
      await context.read<NotificationService>().markAllRead();
      if (!mounted) return;
      context.read<CustomerPrefsProvider>().setUnreadCount(0);
      setState(() {
        _items = _items
            .map(
              (n) => AppNotificationModel(
                id: n.id,
                title: n.title,
                body: n.body,
                kind: n.kind,
                isRead: true,
                createdAt: n.createdAt,
                orderNumber: n.orderNumber,
                promoCode: n.promoCode,
              ),
            )
            .toList();
      });
    } catch (_) {}
  }

  IconData _iconFor(String kind) => switch (kind) {
        'order' => Icons.delivery_dining_rounded,
        'loyalty' => Icons.card_giftcard_rounded,
        'marketing' => Icons.campaign_rounded,
        _ => Icons.notifications_rounded,
      };

  Color _colorFor(String kind) => switch (kind) {
        'order' => AppTheme.herb,
        'loyalty' => AppTheme.amberWarm,
        'marketing' => AppTheme.saffron,
        _ => AppTheme.espresso,
      };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: <Widget>[
          if (_items.any((n) => !n.isRead))
            TextButton(
              onPressed: _markAllRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: _loading
          ? const LoadingView(message: 'Fetching updates...')
          : _error != null
              ? ErrorStateView(message: _error!, onRetry: _load)
              : _items.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.notifications_none_rounded,
                      title: 'All caught up!',
                      subtitle: 'Order status updates, exclusive deals, and loyalty rewards will appear here.',
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                        itemCount: _items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final n = _items[idx];
                          final accent = _colorFor(n.kind);
                          return InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () async {
                              if (!n.isRead) {
                                context.read<NotificationService>().markRead(n.id).catchError((_) {});
                                context.read<CustomerPrefsProvider>().refreshUnread();
                                setState(() {
                                  _items[idx] = AppNotificationModel(
                                    id: n.id,
                                    title: n.title,
                                    body: n.body,
                                    kind: n.kind,
                                    isRead: true,
                                    createdAt: n.createdAt,
                                    orderNumber: n.orderNumber,
                                    promoCode: n.promoCode,
                                  );
                                });
                              }
                              if (n.orderNumber != null && mounted) {
                                context.go('/orders');
                              } else if (n.promoCode != null && n.promoCode!.isNotEmpty) {
                                final messenger = ScaffoldMessenger.of(context);
                                await Clipboard.setData(ClipboardData(text: n.promoCode!));
                                messenger.showSnackBar(
                                  SnackBar(content: Text('Voucher "${n.promoCode}" copied!')),
                                );
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? (n.isRead ? AppTheme.darkSurface : AppTheme.saffron.withValues(alpha: 0.22))
                                    : (n.isRead ? Colors.white : AppTheme.sandSoft.withValues(alpha: 0.72)),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: n.isRead
                                      ? (isDark ? AppTheme.darkBorder : AppTheme.sandBorder)
                                      : accent.withValues(alpha: 0.55),
                                  width: n.isRead ? 1 : 1.4,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(_iconFor(n.kind), color: accent, size: 22),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Row(
                                          children: <Widget>[
                                            Expanded(
                                              child: Text(
                                                n.title,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w800,
                                                  color: isDark ? AppTheme.darkText : AppTheme.espresso,
                                                ),
                                              ),
                                            ),
                                            if (!n.isRead)
                                              Container(
                                                width: 8,
                                                height: 8,
                                                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          n.body,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            height: 1.35,
                                            color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: <Widget>[
                                            Text(
                                              AppFormatters.formatDateTime(n.createdAt),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                                              ),
                                            ),
                                            if (n.promoCode != null && n.promoCode!.isNotEmpty) ...<Widget>[
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: AppTheme.herbSoft,
                                                  borderRadius: BorderRadius.circular(99),
                                                ),
                                                child: Text(
                                                  'Tap to copy: ${n.promoCode}',
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                    color: AppTheme.herb,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
