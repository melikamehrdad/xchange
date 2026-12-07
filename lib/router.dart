import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'services/auth_service.dart';
import 'ui/auth_screens.dart';
import 'ui/markets_screen.dart';
import 'ui/profile_screen.dart';
import 'ui/shell.dart';
import 'ui/trade_screen.dart';
import 'ui/wallet_screen.dart';

GoRouter buildRouter(AuthService auth) => GoRouter(
      initialLocation: '/markets',
      refreshListenable: auth,
      redirect: (context, state) {
        final loc = state.matchedLocation;
        final inAuth = loc == '/login' || loc == '/register';
        if (!auth.isLoggedIn) return inAuth ? null : '/login';
        return inAuth ? '/markets' : null;
      },
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
        ShellRoute(
          builder: (_, state, child) => AppShell(location: state.matchedLocation, child: child),
          routes: [
            GoRoute(path: '/markets', builder: (_, _) => const MarketsScreen()),
            GoRoute(
              path: '/trade',
              builder: (_, state) => TradeScreen(
                key: ValueKey(state.uri.toString()),
                initialSymbol: state.uri.queryParameters['symbol'] ?? 'BTC',
                initialSell: state.uri.queryParameters['side'] == 'sell',
              ),
            ),
            GoRoute(path: '/wallet', builder: (_, _) => const WalletScreen()),
            GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
          ],
        ),
      ],
    );
