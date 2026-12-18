import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/config/app_config.dart';
import 'core/state/shops.dart';
import 'core/theme/app_theme.dart';
import 'core/update/app_update.dart';
import 'features/account/account_screen.dart';
import 'features/business/business_ui.dart';
import 'features/cart/cart_screen.dart';
import 'features/catalog/catalog_screen.dart';
import 'features/catalog/product_detail_screen.dart';
import 'features/checkout/checkout_screen.dart';
import 'features/orders/order_detail_screen.dart';
import 'features/orders/order_placed_screen.dart';
import 'features/orders/orders_screen.dart';
import 'features/shell/home_shell.dart';
import 'features/start/start_screen.dart';

final _rootKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  // Re-run redirects when stores become available or go away.
  final hasShops = ValueNotifier(ref.read(shopsProvider).hasStores);
  ref.listen(shopsProvider, (_, s) => hasShops.value = s.hasStores);
  ref.onDispose(hasShops.dispose);

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/shop',
    refreshListenable: hasShops,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      if (!hasShops.value) return loc == '/start' ? null : '/start';
      if (loc == '/start') return '/shop';
      return null;
    },
    routes: [
      GoRoute(path: '/start', builder: (_, _) => const StartScreen()),
      GoRoute(
        path: '/product/:id',
        builder: (_, s) =>
            ProductDetailScreen(productId: s.pathParameters['id']!),
      ),
      GoRoute(path: '/checkout', builder: (_, _) => const CheckoutScreen()),
      GoRoute(
        path: '/placed/:key',
        builder: (_, s) =>
            OrderPlacedScreen(orderKey: s.pathParameters['key']!),
      ),
      GoRoute(
        path: '/businesses',
        builder: (_, _) => const BusinessesScreen(),
        routes: [
          GoRoute(path: 'new', builder: (_, _) => const BusinessFormScreen()),
          GoRoute(
            path: 'edit/:key',
            builder: (_, s) =>
                BusinessFormScreen(editKey: s.pathParameters['key']),
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/shop', builder: (_, _) => const CatalogScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/orders',
                builder: (_, _) => const OrdersScreen(),
                routes: [
                  GoRoute(
                    path: ':key',
                    parentNavigatorKey: _rootKey,
                    builder: (_, s) =>
                        OrderDetailScreen(orderKey: s.pathParameters['key']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/account',
                builder: (_, _) => const AccountScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class ShopApp extends ConsumerWidget {
  const ShopApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keeps the background update checks alive, without rebuilding the app.
    ref.listen(appUpdateProvider, (_, _) {});
    return MaterialApp.router(
      title: 'TruERP Shop',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
