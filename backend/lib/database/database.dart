import 'dart:io';
import 'package:sqlite3/sqlite3.dart';

class ExchangeDatabase {
  ExchangeDatabase(this.db);
  final Database db;

  static ExchangeDatabase open(String path) {
    if (path != ':memory:') File(path).parent.createSync(recursive: true);
    final db = sqlite3.open(path);
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA busy_timeout = 5000');
    final version = db.select('PRAGMA user_version').first.values.first as int;
    if (version > 1) throw StateError('Unsupported database version $version');
    if (version == 0) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
CREATE TABLE users (
  id INTEGER PRIMARY KEY, email TEXT NOT NULL UNIQUE COLLATE NOCASE,
  password_hash TEXT NOT NULL, name TEXT NOT NULL, phone TEXT NOT NULL DEFAULT '',
  created_at TEXT NOT NULL, updated_at TEXT NOT NULL
);
CREATE TABLE assets (
  id INTEGER PRIMARY KEY, symbol TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL, current_price INTEGER NOT NULL, base_price INTEGER NOT NULL
);
CREATE TABLE wallets (
  id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id),
  asset_id INTEGER NOT NULL REFERENCES assets(id), balance INTEGER NOT NULL DEFAULT 0 CHECK(balance >= 0),
  created_at TEXT NOT NULL, updated_at TEXT NOT NULL, UNIQUE(user_id, asset_id)
);
CREATE TABLE transactions (
  id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id),
  type TEXT NOT NULL, asset_symbol TEXT NOT NULL REFERENCES assets(symbol),
  amount INTEGER NOT NULL, price INTEGER NOT NULL, fee INTEGER NOT NULL,
  total INTEGER NOT NULL, status TEXT NOT NULL, reference TEXT NOT NULL UNIQUE,
  note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL
);
CREATE TABLE trades (
  id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id),
  transaction_id INTEGER NOT NULL REFERENCES transactions(id),
  symbol TEXT NOT NULL REFERENCES assets(symbol), side TEXT NOT NULL,
  quantity INTEGER NOT NULL, price INTEGER NOT NULL, fee INTEGER NOT NULL,
  total INTEGER NOT NULL, created_at TEXT NOT NULL
);
CREATE TABLE ledger_entries (
  id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id),
  transaction_id INTEGER NOT NULL REFERENCES transactions(id),
  asset_symbol TEXT NOT NULL REFERENCES assets(symbol), amount INTEGER NOT NULL,
  entry_type TEXT NOT NULL, description TEXT NOT NULL, created_at TEXT NOT NULL
);
CREATE TABLE sessions (
  id TEXT PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id),
  refresh_hash TEXT NOT NULL UNIQUE, expires_at INTEGER NOT NULL, revoked INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE idempotency_keys (
  user_id INTEGER NOT NULL REFERENCES users(id), key TEXT NOT NULL,
  request_hash TEXT NOT NULL, transaction_id INTEGER NOT NULL REFERENCES transactions(id),
  PRIMARY KEY(user_id, key)
);
CREATE INDEX transactions_user_idx ON transactions(user_id, id DESC);
CREATE INDEX trades_user_idx ON trades(user_id, id DESC);
CREATE INDEX ledger_user_asset_idx ON ledger_entries(user_id, asset_symbol);
CREATE INDEX sessions_user_idx ON sessions(user_id);
PRAGMA user_version = 1;
''');
        final assets = [
          ['USD', 'US Dollar', 100000000],
          ['BTC', 'Bitcoin', 6700000000000],
          ['ETH', 'Ethereum', 350000000000],
          ['BNB', 'BNB', 59000000000],
          ['SOL', 'Solana', 16500000000],
          ['XRP', 'XRP', 52000000],
          ['ADA', 'Cardano', 45000000],
          ['DOGE', 'Dogecoin', 16000000],
        ];
        for (final asset in assets) {
          db.execute(
            'INSERT INTO assets(symbol,name,current_price,base_price) VALUES(?,?,?,?)',
            [...asset, asset[2]],
          );
        }
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }
    return ExchangeDatabase(db);
  }

  T transaction<T>(T Function() action) {
    db.execute('BEGIN IMMEDIATE');
    try {
      final result = action();
      db.execute('COMMIT');
      return result;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void close() => db.dispose();
}
