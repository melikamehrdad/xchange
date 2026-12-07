import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../services/auth_service.dart';
import '../services/market_service.dart';
import '../services/wallet_service.dart';
import '../utils/money.dart';

class ExchangeApi {
  ExchangeApi(this.auth, this.market, this.wallet);
  final AuthService auth;
  final SimulatedPriceProvider market;
  final WalletService wallet;

  Response _json(Object? body, [int status = 200]) => Response(
    status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<Map<String, dynamic>> _body(Request request) async {
    final text = await request.readAsString();
    if (text.length > 16384)
      throw InputException('Request body too large', 413);
    try {
      final value = jsonDecode(text);
      if (value is! Map<String, dynamic>)
        throw InputException('Expected a JSON object');
      return value;
    } on FormatException {
      throw InputException('Invalid JSON');
    }
  }

  Handler get handler {
    final router = Router();
    router.post(
      '/api/auth/register',
      (Request r) async => _json(await auth.register(await _body(r)), 201),
    );
    router.post(
      '/api/auth/login',
      (Request r) async => _json(await auth.login(await _body(r))),
    );
    router.post(
      '/api/auth/refresh',
      (Request r) async =>
          _json(auth.refresh((await _body(r))['refresh_token'])),
    );
    router.post('/api/auth/logout', (Request r) {
      auth.logout(auth.authorize(r.headers['authorization']).sid);
      return _json({'message': 'Signed out'});
    });
    router.get(
      '/api/users/me',
      (Request r) =>
          _json(auth.user(auth.authorize(r.headers['authorization']).userId)),
    );
    router.patch(
      '/api/users/me',
      (Request r) async => _json(
        auth.updateUser(
          auth.authorize(r.headers['authorization']).userId,
          await _body(r),
        ),
      ),
    );
    router.patch('/api/users/me/password', (Request r) async {
      final userId = auth.authorize(r.headers['authorization']).userId;
      await auth.changePassword(userId, await _body(r));
      return _json({'message': 'Password changed; sign in again'});
    });
    router.get('/api/markets', (Request r) => _json(market.markets()));
    router.get('/api/markets/<symbol>', (Request r, String symbol) {
      final found = market
          .markets()
          .where((m) => m['symbol'] == symbol)
          .toList();
      if (found.isEmpty) throw InputException('Unknown asset', 404);
      return _json(found.first);
    });
    router.get('/api/markets/<symbol>/candles', (Request r, String symbol) {
      if (!market.markets().any((m) => m['symbol'] == symbol))
        throw InputException('Unknown asset', 404);
      return _json(
        market.candles(symbol, r.url.queryParameters['range'] ?? '1H'),
      );
    });
    router.get(
      '/api/wallet',
      (Request r) => _json({
        'assets': wallet.balances(
          auth.authorize(r.headers['authorization']).userId,
        ),
      }),
    );
    router.get(
      '/api/wallet/assets',
      (Request r) => _json(
        wallet.balances(auth.authorize(r.headers['authorization']).userId),
      ),
    );
    router.get(
      '/api/wallet/transactions',
      (Request r) => _json(
        wallet.history(auth.authorize(r.headers['authorization']).userId),
      ),
    );
    router.post(
      '/api/wallet/deposit',
      (Request r) async => _json(
        wallet.transfer(
          auth.authorize(r.headers['authorization']).userId,
          true,
          await _body(r),
          r.headers['idempotency-key'],
        ),
        201,
      ),
    );
    router.post(
      '/api/wallet/withdraw',
      (Request r) async => _json(
        wallet.transfer(
          auth.authorize(r.headers['authorization']).userId,
          false,
          await _body(r),
          r.headers['idempotency-key'],
        ),
        201,
      ),
    );
    router.post(
      '/api/trades/buy',
      (Request r) async => _json(
        wallet.trade(
          auth.authorize(r.headers['authorization']).userId,
          'buy',
          await _body(r),
          r.headers['idempotency-key'],
        ),
        201,
      ),
    );
    router.post(
      '/api/trades/sell',
      (Request r) async => _json(
        wallet.trade(
          auth.authorize(r.headers['authorization']).userId,
          'sell',
          await _body(r),
          r.headers['idempotency-key'],
        ),
        201,
      ),
    );
    router.get(
      '/api/trades/history',
      (Request r) => _json(
        wallet.history(
          auth.authorize(r.headers['authorization']).userId,
          trades: true,
        ),
      ),
    );
    return (Request request) async {
      final origin = request.headers['origin'];
      final uri = origin == null ? null : Uri.tryParse(origin);
      // Only local development origins are allowed; native apps do not send Origin.
      final allowed =
          uri != null &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          (uri.host == 'localhost' || uri.host == '127.0.0.1');
      final headers = <String, String>{
        if (allowed) 'access-control-allow-origin': origin!,
        'access-control-allow-methods': 'GET, POST, PATCH, OPTIONS',
        'access-control-allow-headers':
            'Content-Type, Authorization, Idempotency-Key',
        'vary': 'Origin',
      };
      if (request.method == 'OPTIONS') return Response.ok('', headers: headers);
      try {
        return (await router.call(request)).change(headers: headers);
      } on InputException catch (e) {
        return _json({'error': e.message}, e.status).change(headers: headers);
      } catch (e, stack) {
        stderr.writeln('API error: $e\n$stack');
        return _json({
          'error': 'Internal server error',
        }, 500).change(headers: headers);
      }
    };
  }
}
