import '../database/database.dart';
import '../utils/money.dart';

abstract interface class PriceProvider {
  int price(String symbol);
  List<Map<String, Object>> candles(String symbol, String range);
}

class SimulatedPriceProvider implements PriceProvider {
  SimulatedPriceProvider(this.database);
  final ExchangeDatabase database;

  int _base(String symbol) {
    final rows = database.db.select(
      'SELECT base_price FROM assets WHERE symbol=?',
      [symbol],
    );
    if (rows.isEmpty) throw InputException('Unknown asset', 404);
    return rows.first['base_price'] as int;
  }

  int _at(String symbol, int minute) {
    final base = _base(symbol);
    if (symbol == 'USD') return base;
    final offset = symbol.codeUnits.fold<int>(0, (a, b) => a + b);
    final wave = ((minute + offset) % 120);
    final change = wave <= 60 ? wave - 30 : 90 - wave;
    return checked(
      BigInt.from(base) * BigInt.from(10000 + change * 3) ~/ BigInt.from(10000),
    );
  }

  @override
  int price(String symbol) {
    final value = _at(
      symbol,
      DateTime.now().toUtc().millisecondsSinceEpoch ~/ 60000,
    );
    database.db.execute('UPDATE assets SET current_price=? WHERE symbol=?', [
      value,
      symbol,
    ]);
    return value;
  }

  @override
  List<Map<String, Object>> candles(String symbol, String range) {
    final step = switch (range) {
      '1H' => 1,
      '4H' => 4,
      '1D' => 24,
      _ => 0,
    };
    if (step == 0) throw InputException('Range must be 1H, 4H or 1D');
    final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 60000;
    return List.generate(60, (index) {
      final minute = now - (59 - index) * step;
      final open = _at(symbol, minute - step);
      final close = _at(symbol, minute);
      return {
        'time': DateTime.fromMillisecondsSinceEpoch(
          minute * 60000,
          isUtc: true,
        ).toIso8601String(),
        'open': formatAmount(open),
        'high': formatAmount(open > close ? open : close),
        'low': formatAmount(open < close ? open : close),
        'close': formatAmount(close),
      };
    });
  }

  List<Map<String, Object>> markets() => database.db
      .select("SELECT symbol,name FROM assets WHERE symbol != 'USD'")
      .map(
        (row) => {
          'symbol': row['symbol'] as String,
          'name': row['name'] as String,
          'current_price': formatAmount(price(row['symbol'] as String)),
          'simulated': true,
        },
      )
      .toList();
}
