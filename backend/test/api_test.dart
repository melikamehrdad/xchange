import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:xchange_backend/database/database.dart';
import 'package:xchange_backend/routes/api.dart';
import 'package:xchange_backend/services/auth_service.dart';
import 'package:xchange_backend/services/market_service.dart';
import 'package:xchange_backend/services/wallet_service.dart';
import 'package:xchange_backend/utils/money.dart';

void main() {
  late ExchangeDatabase db;
  late Handler handler;

  setUp(() {
    db = ExchangeDatabase.open(':memory:');
    final auth = AuthService(db, 'test-only-secret-at-least-32-characters');
    final market = SimulatedPriceProvider(db);
    handler = ExchangeApi(
      auth,
      market,
      WalletService(db, market, auth),
    ).handler;
  });
  tearDown(() => db.close());

  Future<(int, dynamic)> call(
    String method,
    String path, {
    Map<String, Object?>? body,
    String? token,
    String? key,
  }) async {
    final response = await handler(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {
          if (token != null) 'authorization': 'Bearer $token',
          if (key != null) 'idempotency-key': key,
          'content-type': 'application/json',
        },
        body: body == null ? null : jsonEncode(body),
      ),
    );
    return (response.statusCode, jsonDecode(await response.readAsString()));
  }

  Future<String> register() async {
    final (status, body) = await call(
      'POST',
      '/api/auth/register',
      body: {
        'email': 'test@example.com',
        'password': 'password123',
        'name': 'Test',
      },
    );
    expect(status, 201);
    return body['access_token'] as String;
  }

  test(
    'registration, duplicate, login, refresh, logout and authorization',
    () async {
      final token = await register();
      expect(
        db.db.select('SELECT password_hash FROM users').first['password_hash'],
        isNot(contains('password123')),
      );
      expect(
        (await call(
          'POST',
          '/api/auth/register',
          body: {
            'email': 'TEST@example.com',
            'password': 'password123',
            'name': 'Other',
          },
        )).$1,
        409,
      );
      expect(
        (await call(
          'POST',
          '/api/auth/login',
          body: {'email': 'test@example.com', 'password': 'wrongpass'},
        )).$1,
        401,
      );
      final login = await call(
        'POST',
        '/api/auth/login',
        body: {'email': 'test@example.com', 'password': 'password123'},
      );
      expect(login.$1, 200);
      final refresh = login.$2['refresh_token'] as String;
      expect(
        (await call(
          'POST',
          '/api/auth/refresh',
          body: {'refresh_token': refresh},
        )).$1,
        200,
      );
      expect(
        (await call(
          'POST',
          '/api/auth/refresh',
          body: {'refresh_token': refresh},
        )).$1,
        401,
      );
      expect((await call('GET', '/api/users/me', token: token)).$1, 200);
      expect((await call('POST', '/api/auth/logout', token: token)).$1, 200);
      expect((await call('GET', '/api/users/me', token: token)).$1, 401);
    },
  );

  test(
    'transfers, trades, idempotency, concurrency and ledger consistency',
    () async {
      final token = await register();
      expect((await call('GET', '/api/wallet/assets', token: token)).$1, 200);
      expect(
        (await call(
          'POST',
          '/api/wallet/deposit',
          token: token,
          body: {'symbol': 'USD', 'amount': '1000'},
        )).$1,
        201,
      );
      expect(
        (await call(
          'POST',
          '/api/wallet/withdraw',
          token: token,
          body: {'symbol': 'USD', 'amount': '1000', 'destination': 'demo'},
        )).$1,
        409,
      );
      expect(
        (await call(
          'POST',
          '/api/wallet/withdraw',
          token: token,
          body: {'symbol': 'USD', 'amount': '10', 'destination': 'demo'},
        )).$1,
        201,
      );
      final balances =
          (await call('GET', '/api/wallet/assets', token: token)).$2 as List;
      expect(
        balances.firstWhere((a) => a['symbol'] == 'USD')['balance'],
        '989',
      );
      final transfer = await call(
        'POST',
        '/api/wallet/deposit',
        token: token,
        key: 'deposit-key',
        body: {'symbol': 'USD', 'amount': '1'},
      );
      final transferRetry = await call(
        'POST',
        '/api/wallet/deposit',
        token: token,
        key: 'deposit-key',
        body: {'symbol': 'USD', 'amount': '1'},
      );
      expect(transferRetry.$2['id'], transfer.$2['id']);
      expect(
        (await call(
          'POST',
          '/api/wallet/deposit',
          token: token,
          key: 'deposit-key',
          body: {'symbol': 'USD', 'amount': '2'},
        )).$1,
        409,
      );
      final requests = await Future.wait([
        call(
          'POST',
          '/api/trades/buy',
          token: token,
          key: 'first-key',
          body: {'symbol': 'BTC', 'spend': '700'},
        ),
        call(
          'POST',
          '/api/trades/buy',
          token: token,
          key: 'second-key',
          body: {'symbol': 'BTC', 'spend': '700'},
        ),
      ]);
      expect(requests.map((r) => r.$1).toList()..sort(), [201, 409]);
      final first = requests.firstWhere((r) => r.$1 == 201);
      final key = requests.first.$1 == 201 ? 'first-key' : 'second-key';
      final retry = await call(
        'POST',
        '/api/trades/buy',
        token: token,
        key: key,
        body: {'symbol': 'BTC', 'spend': '700'},
      );
      expect(retry.$2['id'], first.$2['id']);
      expect(
        (await call(
          'POST',
          '/api/trades/buy',
          token: token,
          key: key,
          body: {'symbol': 'BTC', 'spend': '1'},
        )).$1,
        409,
      );
      expect(
        (await call(
          'POST',
          '/api/trades/sell',
          token: token,
          key: 'selling-key',
          body: {'symbol': 'BTC', 'quantity': first.$2['amount']},
        )).$1,
        201,
      );
      final trades = db.db.select('SELECT * FROM trades');
      expect(trades.length, 2);
      for (final trade in trades) {
        expect(
          trade['fee'],
          (multiply(trade['quantity'] as int, trade['price'] as int) ~/ 1000),
        );
      }
      final mismatch = db.db.select('''
SELECT w.balance, COALESCE(SUM(l.amount),0) ledger
FROM wallets w JOIN assets a ON a.id=w.asset_id
LEFT JOIN ledger_entries l ON l.user_id=w.user_id AND l.asset_symbol=a.symbol
GROUP BY w.id HAVING w.balance != ledger
''');
      expect(mismatch, isEmpty);
      expect(
        (await call('GET', '/api/trades/history', token: token)).$2,
        hasLength(2),
      );
    },
  );

  test('users have separate wallets and failed operations roll back', () async {
    final first = await register();
    final secondResponse = await call(
      'POST',
      '/api/auth/register',
      body: {
        'email': 'second@example.com',
        'password': 'password123',
        'name': 'Second',
      },
    );
    final second = secondResponse.$2['access_token'] as String;
    await call(
      'POST',
      '/api/wallet/deposit',
      token: first,
      body: {'symbol': 'ETH', 'amount': '1.00000001'},
    );
    final firstAssets =
        (await call('GET', '/api/wallet/assets', token: first)).$2 as List;
    final secondAssets =
        (await call('GET', '/api/wallet/assets', token: second)).$2 as List;
    expect(
      firstAssets.firstWhere((a) => a['symbol'] == 'ETH')['balance'],
      '1.00000001',
    );
    expect(
      secondAssets.firstWhere((a) => a['symbol'] == 'ETH')['balance'],
      '0',
    );
    final before = db.db
        .select('SELECT COUNT(*) AS n FROM transactions')
        .first['n'];
    expect(
      (await call(
        'POST',
        '/api/trades/sell',
        token: second,
        key: 'no-balance-key',
        body: {'symbol': 'ETH', 'quantity': '1'},
      )).$1,
      409,
    );
    expect(
      db.db.select('SELECT COUNT(*) AS n FROM transactions').first['n'],
      before,
    );
    expect(
      (await call(
        'POST',
        '/api/wallet/deposit',
        token: first,
        body: {'symbol': 'ETH', 'amount': '0.000000001'},
      )).$1,
      400,
    );
    expect(
      (await call(
        'PATCH',
        '/api/users/me',
        token: second,
        body: {'name': 'Changed', 'phone': '123'},
      )).$1,
      200,
    );
    expect(
      (await call('GET', '/api/users/me', token: first)).$2['name'],
      'Test',
    );
    expect(
      (await call('GET', '/api/markets/BTC/candles?range=1D')).$2,
      hasLength(60),
    );
    expect(
      (await call('GET', '/api/markets/BTC/candles?range=unknown')).$1,
      400,
    );
  });

  test(
    'password changes verify the current password and revoke sessions',
    () async {
      final token = await register();
      expect(
        (await call(
          'PATCH',
          '/api/users/me/password',
          token: token,
          body: {
            'current_password': 'incorrect',
            'new_password': 'new-password',
          },
        )).$1,
        400,
      );
      expect(
        (await call(
          'PATCH',
          '/api/users/me/password',
          token: token,
          body: {
            'current_password': 'password123',
            'new_password': 'new-password',
          },
        )).$1,
        200,
      );
      expect((await call('GET', '/api/users/me', token: token)).$1, 401);
      expect(
        (await call(
          'POST',
          '/api/auth/login',
          body: {'email': 'test@example.com', 'password': 'password123'},
        )).$1,
        401,
      );
      expect(
        (await call(
          'POST',
          '/api/auth/login',
          body: {'email': 'test@example.com', 'password': 'new-password'},
        )).$1,
        200,
      );
    },
  );

  test('concurrent connections cannot spend the same balance', () async {
    final directory = Directory.systemTemp.createTempSync('xchange-test-');
    final path = '${directory.path}/exchange.db';
    final persistent = ExchangeDatabase.open(path);
    try {
      final auth = AuthService(
        persistent,
        'test-only-secret-at-least-32-characters',
      );
      await auth.register({
        'email': 'race@example.com',
        'password': 'password123',
        'name': 'Race',
      });
      final market = SimulatedPriceProvider(persistent);
      WalletService(
        persistent,
        market,
        auth,
      ).transfer(1, true, {'symbol': 'USD', 'amount': '100'}, null);

      Future<String> attempt(String key) => Isolate.run(() {
        final connection = ExchangeDatabase.open(path);
        try {
          final auth = AuthService(
            connection,
            'test-only-secret-at-least-32-characters',
          );
          final market = SimulatedPriceProvider(connection);
          WalletService(
            connection,
            market,
            auth,
          ).trade(1, 'buy', {'symbol': 'BTC', 'spend': '80'}, key);
          return 'ok';
        } on InputException catch (e) {
          return 'error:${e.status}';
        } finally {
          connection.close();
        }
      });

      final results = await Future.wait([
        attempt('race-key-one'),
        attempt('race-key-two'),
      ]);
      expect(results..sort(), ['error:409', 'ok']);
      expect(
        persistent.db.select('SELECT COUNT(*) AS n FROM trades').first['n'],
        1,
      );
      final mismatch = persistent.db.select('''
SELECT w.balance, COALESCE(SUM(l.amount),0) ledger
FROM wallets w JOIN assets a ON a.id=w.asset_id
LEFT JOIN ledger_entries l ON l.user_id=w.user_id AND l.asset_symbol=a.symbol
GROUP BY w.id HAVING w.balance != ledger
''');
      expect(mismatch, isEmpty);
    } finally {
      persistent.close();
      directory.deleteSync(recursive: true);
    }
  });
}
