import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../database/database.dart';
import '../utils/money.dart';
import 'auth_service.dart';
import 'market_service.dart';

class WalletService {
  WalletService(this.database, this.market, this.auth);
  final ExchangeDatabase database;
  final PriceProvider market;
  final AuthService auth;

  String _symbol(Object? value, {bool cryptoOnly = false}) {
    if (value is! String ||
        !RegExp(r'^[A-Z]{3,5}$').hasMatch(value) ||
        (cryptoOnly && value == 'USD') ||
        database.db.select('SELECT id FROM assets WHERE symbol=?', [
          value,
        ]).isEmpty) {
      throw InputException('Unknown asset');
    }
    return value;
  }

  List<Map<String, Object?>> balances(int userId) => database.db
      .select(
        '''
SELECT a.symbol,a.name,COALESCE(w.balance,0) balance FROM assets a
LEFT JOIN wallets w ON w.asset_id=a.id AND w.user_id=? ORDER BY a.id
''',
        [userId],
      )
      .map(
        (r) => {
          'symbol': r['symbol'],
          'name': r['name'],
          'balance': formatAmount(r['balance'] as int),
        },
      )
      .toList();

  List<Map<String, Object?>> history(int userId, {bool trades = false}) {
    final rows = database.db.select(
      trades
          ? 'SELECT * FROM trades WHERE user_id=? ORDER BY id DESC'
          : 'SELECT * FROM transactions WHERE user_id=? ORDER BY id DESC',
      [userId],
    );
    return rows.map((row) {
      final map = Map<String, Object?>.from(row);
      for (final field in ['amount', 'quantity', 'price', 'fee', 'total']) {
        if (map[field] is int) map[field] = formatAmount(map[field] as int);
      }
      return map;
    }).toList();
  }

  int _balance(int userId, String symbol) {
    final rows = database.db.select(
      'SELECT w.balance FROM wallets w JOIN assets a ON a.id=w.asset_id WHERE w.user_id=? AND a.symbol=?',
      [userId, symbol],
    );
    return rows.isEmpty ? 0 : rows.first['balance'] as int;
  }

  void _entry(
    int userId,
    int txId,
    String symbol,
    int delta,
    String description,
    String now,
  ) {
    final balance = checked(
      BigInt.from(_balance(userId, symbol)) + BigInt.from(delta),
    );
    if (balance < 0) throw InputException('Insufficient $symbol balance', 409);
    database.db.execute(
      '''
INSERT INTO wallets(user_id,asset_id,balance,created_at,updated_at)
VALUES(?,(SELECT id FROM assets WHERE symbol=?),?,?,?)
ON CONFLICT(user_id,asset_id) DO UPDATE SET balance=excluded.balance,updated_at=excluded.updated_at
''',
      [userId, symbol, balance, now, now],
    );
    database.db.execute(
      'INSERT INTO ledger_entries(user_id,transaction_id,asset_symbol,amount,entry_type,description,created_at) VALUES(?,?,?,?,?,?,?)',
      [
        userId,
        txId,
        symbol,
        delta,
        delta >= 0 ? 'credit' : 'debit',
        description,
        now,
      ],
    );
  }

  Map<String, Object?> transfer(
    int userId,
    bool deposit,
    Map<String, dynamic> body,
    String? key,
  ) {
    final symbol = _symbol(body['symbol']);
    final amount = parseAmount(body['amount']);
    final destination = body['destination'];
    if (!deposit &&
        (destination is! String ||
            destination.trim().isEmpty ||
            destination.length > 200)) {
      throw InputException('A simulated destination is required');
    }
    if (key != null && !RegExp(r'^[A-Za-z0-9._-]{8,128}$').hasMatch(key)) {
      throw InputException('Invalid Idempotency-Key header');
    }
    final requestHash = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              deposit ? 'deposit' : 'withdraw',
              symbol,
              amount,
              deposit ? null : destination,
            ]),
          ),
        )
        .toString();
    return database.transaction(() {
      if (key != null) {
        final existing = database.db.select(
          'SELECT request_hash,transaction_id FROM idempotency_keys WHERE user_id=? AND key=?',
          [userId, key],
        );
        if (existing.isNotEmpty) {
          if (existing.first['request_hash'] != requestHash) {
            throw InputException(
              'Idempotency key already used for a different request',
              409,
            );
          }
          return history(
            userId,
          ).firstWhere((r) => r['id'] == existing.first['transaction_id']);
        }
      }
      final price = market.price(symbol);
      final fee = !deposit && symbol == 'USD' ? scale : 0;
      final debit = checked(BigInt.from(amount) + BigInt.from(fee));
      final now = DateTime.now().toUtc().toIso8601String();
      final type = deposit ? 'deposit' : 'withdraw';
      database.db.execute(
        'INSERT INTO transactions(user_id,type,asset_symbol,amount,price,fee,total,status,reference,note,created_at) VALUES(?,?,?,?,?,?,?,?,?,?,?)',
        [
          userId,
          type,
          symbol,
          amount,
          price,
          fee,
          multiply(amount, price),
          'simulated',
          auth.randomToken(),
          !deposit ? destination : 'Simulated deposit',
          now,
        ],
      );
      final id = database.db.lastInsertRowId;
      _entry(
        userId,
        id,
        symbol,
        deposit ? amount : -debit,
        'Simulated $type${fee > 0 ? ' including fee' : ''}',
        now,
      );
      if (key != null) {
        database.db.execute(
          'INSERT INTO idempotency_keys(user_id,key,request_hash,transaction_id) VALUES(?,?,?,?)',
          [userId, key, requestHash, id],
        );
      }
      return history(userId).firstWhere((row) => row['id'] == id);
    });
  }

  Map<String, Object?> trade(
    int userId,
    String side,
    Map<String, dynamic> body,
    String? key,
  ) {
    if (key == null || !RegExp(r'^[A-Za-z0-9._-]{8,128}$').hasMatch(key)) {
      throw InputException('A valid Idempotency-Key header is required');
    }
    final symbol = _symbol(body['symbol'], cryptoOnly: true);
    final bool spendMode = side == 'buy' && body.containsKey('spend');
    final input = parseAmount(spendMode ? body['spend'] : body['quantity']);
    final requestHash = sha256
        .convert(utf8.encode('$side:$symbol:$spendMode:$input'))
        .toString();
    return database.transaction(() {
      final existing = database.db.select(
        'SELECT request_hash,transaction_id FROM idempotency_keys WHERE user_id=? AND key=?',
        [userId, key],
      );
      if (existing.isNotEmpty) {
        if (existing.first['request_hash'] != requestHash)
          throw InputException(
            'Idempotency key already used for a different request',
            409,
          );
        return history(
          userId,
        ).firstWhere((r) => r['id'] == existing.first['transaction_id']);
      }
      final price = market.price(symbol);
      final quantity = spendMode
          ? divide(
              checked(
                BigInt.from(input) * BigInt.from(1000) ~/ BigInt.from(1001),
              ),
              price,
            )
          : input;
      final gross = multiply(quantity, price);
      final fee = feeFor(gross);
      final total = side == 'buy'
          ? checked(BigInt.from(gross) + BigInt.from(fee))
          : gross - fee;
      if (quantity == 0 || gross == 0 || total == 0)
        throw InputException('Trade amount is too small');
      final now = DateTime.now().toUtc().toIso8601String();
      database.db.execute(
        'INSERT INTO transactions(user_id,type,asset_symbol,amount,price,fee,total,status,reference,created_at) VALUES(?,?,?,?,?,?,?,?,?,?)',
        [
          userId,
          side,
          symbol,
          quantity,
          price,
          fee,
          total,
          'simulated',
          auth.randomToken(),
          now,
        ],
      );
      final id = database.db.lastInsertRowId;
      _entry(
        userId,
        id,
        'USD',
        side == 'buy' ? -total : total,
        '$side USD including fee',
        now,
      );
      _entry(
        userId,
        id,
        symbol,
        side == 'buy' ? quantity : -quantity,
        '$side asset',
        now,
      );
      database.db.execute(
        'INSERT INTO trades(user_id,transaction_id,symbol,side,quantity,price,fee,total,created_at) VALUES(?,?,?,?,?,?,?,?,?)',
        [userId, id, symbol, side, quantity, price, fee, total, now],
      );
      database.db.execute(
        'INSERT INTO idempotency_keys(user_id,key,request_hash,transaction_id) VALUES(?,?,?,?)',
        [userId, key, requestHash, id],
      );
      return history(userId).firstWhere((r) => r['id'] == id);
    });
  }
}
