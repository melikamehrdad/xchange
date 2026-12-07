import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../services/market_service.dart';
import '../services/wallet_service.dart';

const _tabs = [
  ('/markets', Icons.show_chart, 'Markets'),
  ('/trade', Icons.swap_vert_circle_outlined, 'Trade'),
  ('/wallet', Icons.account_balance_wallet_outlined, 'Wallet'),
  ('/profile', Icons.person_outline, 'Profile'),
];

Future<void> _signOut(BuildContext context) async {
  try {
    await context.read<AuthService>().logout();
  } on AuthException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final index = _tabs
        .indexWhere((t) => location.startsWith(t.$1))
        .clamp(0, _tabs.length - 1);
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final wallet = context.watch<WalletService>();
    final market = context.watch<MarketService>();
    final content = Column(
      children: [
        if (market.error != null)
          MaterialBanner(
            content: Text(market.error!),
            actions: [
              TextButton(
                onPressed: () => market.retry(),
                child: const Text('Retry'),
              ),
            ],
          ),
        if (wallet.error != null)
          MaterialBanner(
            content: Text(wallet.error!),
            actions: [
              TextButton(
                onPressed: () => wallet.refresh(),
                child: const Text('Retry'),
              ),
            ],
          ),
        if (wallet.loading) const LinearProgressIndicator(),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: child,
            ),
          ),
        ),
      ],
    );
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: index,
              labelType: NavigationRailLabelType.all,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Icon(
                  Icons.currency_exchange,
                  color: Color(0xFFF59E0B),
                  size: 28,
                ),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: IconButton(
                      tooltip: 'Sign out',
                      icon: const Icon(Icons.logout),
                      onPressed: () => _signOut(context),
                    ),
                  ),
                ),
              ),
              destinations: [
                for (final t in _tabs)
                  NavigationRailDestination(
                    icon: Icon(t.$2),
                    label: Text(t.$3),
                  ),
              ],
              onDestinationSelected: (i) => context.go(_tabs[i].$1),
            ),
            Expanded(child: content),
          ],
        ),
      );
    }
    return Scaffold(
      body: SafeArea(child: content),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        destinations: [
          for (final t in _tabs)
            NavigationDestination(icon: Icon(t.$2), label: t.$3),
        ],
        onDestinationSelected: (i) => context.go(_tabs[i].$1),
      ),
    );
  }
}
