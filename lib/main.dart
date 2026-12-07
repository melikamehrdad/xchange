import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/api/api_service.dart';
import 'core/api/markets_api_service.dart';
import 'core/theme.dart';
import 'router.dart';
import 'services/auth_service.dart';
import 'services/market_service.dart';
import 'services/wallet_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Bootstrap());
}

Future<({AuthService auth, MarketService market, WalletService wallet})>
_initialize() async {
  final api = ApiService();
  final auth = AuthService(api);
  final market = MarketService(MarketsApiService(api));
  try {
    await market.start();
    await auth.restore();
  } catch (_) {
    market.dispose();
    rethrow;
  }
  final wallet = WalletService(api, market);
  await wallet.bind(auth.user);
  String? lastUser = auth.user?.id;
  auth.addListener(() {
    if (auth.user?.id != lastUser) {
      lastUser = auth.user?.id;
      wallet.bind(auth.user);
    }
  });
  return (auth: auth, market: market, wallet: wallet);
}

class _Bootstrap extends StatefulWidget {
  const _Bootstrap();
  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  late Future<({AuthService auth, MarketService market, WalletService wallet})>
  _future = _initialize();
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return MaterialApp(
          theme: buildTheme(),
          home: Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Unable to connect to the backend: ${snapshot.error}'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => setState(() => _future = _initialize()),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (!snapshot.hasData) {
        return MaterialApp(
          theme: buildTheme(),
          home: const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
        );
      }
      final services = snapshot.data!;
      return MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: services.auth),
          ChangeNotifierProvider.value(value: services.market),
          ChangeNotifierProvider.value(value: services.wallet),
        ],
        child: XchangeApp(auth: services.auth),
      );
    },
  );
}

class XchangeApp extends StatefulWidget {
  const XchangeApp({super.key, required this.auth});
  final AuthService auth;

  @override
  State<XchangeApp> createState() => _XchangeAppState();
}

class _XchangeAppState extends State<XchangeApp> {
  late final _router = buildRouter(widget.auth);

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Xchange',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: _router,
    );
  }
}
