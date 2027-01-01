import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/config/app_config.dart';
import 'core/network/dio_client.dart';
import 'core/theme/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/customer_prefs_provider.dart';
import 'providers/locale_provider.dart';
import 'providers/menu_provider.dart';
import 'providers/orders_provider.dart';
import 'providers/theme_provider.dart';
import 'routing/app_router.dart';
import 'services/agent_service.dart';
import 'services/api_service.dart';
import 'services/auth_service.dart';
import 'services/banner_service.dart';
import 'services/deal_service.dart';
import 'services/extra_services.dart';
import 'services/feature_services.dart';
import 'services/menu_service.dart';
import 'services/order_service.dart';

/// Root Orderyar Customer Mobile App with Multilingual RTL/LTR, Voice AI, QR, Vouchers & Optional AR.
class OrderyarApp extends StatefulWidget {
  const OrderyarApp({super.key});

  @override
  State<OrderyarApp> createState() => _OrderyarAppState();
}

class _OrderyarAppState extends State<OrderyarApp> {
  late final DioClient _dioClient;
  late final ApiService _apiService;
  late final AuthService _authService;
  late final MenuService _menuService;
  late final OrderService _orderService;
  late final AgentService _agentService;
  late final VoucherService _voucherService;
  late final QrService _qrService;
  late final CancellationService _cancellationService;
  late final FeedbackService _feedbackService;
  late final BannerService _bannerService;
  late final DealService _dealService;
  late final PromoVideoService _promoVideoService;
  late final NotificationService _notificationService;
  late final CustomerPrefsService _prefsService;
  late final AuthProvider _authProvider;
  late final CustomerPrefsProvider _prefsProvider;
  late final CartProvider _cartProvider;
  late final OrdersProvider _ordersProvider;
  late final LocaleProvider _localeProvider;
  late final ThemeProvider _themeProvider;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _dioClient = DioClient(
      onUnauthorized: () {
        _authProvider.handleUnauthorized();
        _ordersProvider.clear();
        _prefsProvider.clear();
      },
    );
    _apiService = ApiService(_dioClient);
    _authService = AuthService(_dioClient);
    _menuService = MenuService(_dioClient);
    _orderService = OrderService(_dioClient);
    _agentService = AgentService(_dioClient);
    _voucherService = VoucherService(_dioClient);
    _qrService = QrService(_dioClient);
    _cancellationService = CancellationService(_dioClient);
    _feedbackService = FeedbackService(_dioClient);
    _bannerService = BannerService(_dioClient);
    _dealService = DealService(_dioClient);
    _promoVideoService = PromoVideoService(_dioClient);
    _notificationService = NotificationService(_dioClient);
    _prefsService = CustomerPrefsService(_dioClient);
    _authProvider = AuthProvider(_authService, _dioClient);
    _prefsProvider = CustomerPrefsProvider(
      prefsService: _prefsService,
      notificationService: _notificationService,
    );
    _authProvider.addListener(() {
      if (_authProvider.isAuthenticated) {
        _prefsProvider.syncAll();
      } else {
        _prefsProvider.clear();
      }
    });
    _cartProvider = CartProvider();
    _ordersProvider = OrdersProvider(_orderService);
    _localeProvider = LocaleProvider(_dioClient);
    _themeProvider = ThemeProvider();
    _router = createAppRouter(_authProvider);
    _authProvider.restoreSession();
    _cartProvider.restoreCart();
    _localeProvider.restore();
    _themeProvider.restore();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<DioClient>.value(value: _dioClient),
        Provider<ApiService>.value(value: _apiService),
        Provider<AuthService>.value(value: _authService),
        Provider<MenuService>.value(value: _menuService),
        Provider<OrderService>.value(value: _orderService),
        Provider<AgentService>.value(value: _agentService),
        Provider<VoucherService>.value(value: _voucherService),
        Provider<QrService>.value(value: _qrService),
        Provider<CancellationService>.value(value: _cancellationService),
        Provider<FeedbackService>.value(value: _feedbackService),
        Provider<BannerService>.value(value: _bannerService),
        Provider<DealService>.value(value: _dealService),
        Provider<PromoVideoService>.value(value: _promoVideoService),
        Provider<NotificationService>.value(value: _notificationService),
        Provider<CustomerPrefsService>.value(value: _prefsService),
        ChangeNotifierProvider<AuthProvider>.value(value: _authProvider),
        ChangeNotifierProvider<CustomerPrefsProvider>.value(value: _prefsProvider),
        ChangeNotifierProvider<CartProvider>.value(value: _cartProvider),
        ChangeNotifierProvider<OrdersProvider>.value(value: _ordersProvider),
        ChangeNotifierProvider<LocaleProvider>.value(value: _localeProvider),
        ChangeNotifierProvider<ThemeProvider>.value(value: _themeProvider),
        ChangeNotifierProvider<MenuProvider>(create: (_) => MenuProvider(_menuService)),
      ],
      child: Consumer2<LocaleProvider, ThemeProvider>(
        builder: (context, localeProvider, themeProvider, _) {
          return MaterialApp.router(
            title: AppConfig.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: themeProvider.themeMode,
            locale: localeProvider.flutterLocale,
            supportedLocales: const <Locale>[Locale('en'), Locale('ur')],
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            routerConfig: _router,
          );
        },
      ),
    );
  }
}
