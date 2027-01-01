import 'package:go_router/go_router.dart';

import '../models/menu_item.dart';
import '../models/order.dart';
import '../providers/auth_provider.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/customer/ar_dish_viewer_screen.dart';
import '../screens/customer/assistant_screen.dart';
import '../screens/customer/cart_screen.dart';
import '../screens/customer/categories_screen.dart';
import '../screens/customer/checkout_screen.dart';
import '../screens/customer/food_detail_screen.dart';
import '../screens/customer/home_screen.dart';
import '../screens/customer/menu_screen.dart';
import '../screens/customer/notifications_screen.dart';
import '../screens/customer/onboarding_screen.dart';
import '../screens/customer/order_confirmation_screen.dart';
import '../screens/customer/orders_screen.dart';
import '../screens/customer/profile_screen.dart';
import '../screens/customer/qr_scanner_screen.dart';
import '../screens/customer/splash_screen.dart';
import '../widgets/common/app_shell.dart';

/// GoRouter configuration with Splash, Onboarding, Auth, Checkout, and Bottom-Nav Shell.
GoRouter createAppRouter(AuthProvider authProvider) {
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: authProvider,
    redirect: (context, state) {
      final path = state.matchedLocation;
      if (path == '/checkout' && !authProvider.isAuthenticated) {
        return '/login';
      }
      return null;
    },
    routes: <RouteBase>[
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/categories', builder: (_, _) => const CategoriesScreen()),
      GoRoute(path: '/qr-scan', builder: (_, _) => const QrScannerScreen()),
      GoRoute(
        path: '/ar-view',
        builder: (_, state) => ArDishViewerScreen(item: state.extra as MenuItem),
      ),
      GoRoute(
        path: '/menu/:id',
        builder: (_, state) => FoodDetailScreen(itemId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
      GoRoute(path: '/checkout', builder: (_, _) => const CheckoutScreen()),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(
        path: '/order-confirmation',
        builder: (_, state) => OrderConfirmationScreen(
          order: state.extra is OrderModel ? state.extra as OrderModel : null,
        ),
      ),

      // Persistent 5-tab Material 3 Bottom Navigation Shell
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShell(navigationShell: navigationShell),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/menu',
                builder: (_, state) => MenuScreen(
                  initialCategoryId: state.uri.queryParameters['category'],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(path: '/assistant', builder: (_, _) => const AssistantScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(path: '/orders', builder: (_, _) => const OrdersScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
            ],
          ),
        ],
      ),
    ],
  );
}
