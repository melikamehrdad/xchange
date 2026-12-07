class Coin {
  const Coin(this.symbol, this.name, this.basePrice, this.volatility);
  final String symbol;
  final String name;
  final double basePrice;
  final double volatility;
}

const coins = <Coin>[
  Coin('BTC', 'Bitcoin', 67000, 0.004),
  Coin('ETH', 'Ethereum', 3500, 0.005),
  Coin('BNB', 'BNB', 590, 0.005),
  Coin('SOL', 'Solana', 165, 0.008),
  Coin('XRP', 'XRP', 0.52, 0.007),
  Coin('ADA', 'Cardano', 0.45, 0.008),
  Coin('DOGE', 'Dogecoin', 0.16, 0.011),
];

Coin coinOf(String symbol) => coins.firstWhere((c) => c.symbol == symbol);

enum TxType { buy, sell, deposit, withdraw }

class AppUser {
  AppUser({required this.id, required this.name, required this.email, this.phone = '', required this.createdAt});
  final String id; // normalized email
  final String name;
  final String email;
  final String phone;
  final DateTime createdAt;

  AppUser copyWith({String? name, String? phone}) =>
      AppUser(id: id, name: name ?? this.name, email: email, phone: phone ?? this.phone, createdAt: createdAt);

  factory AppUser.fromMap(String id, Map<String, Object?> m) => AppUser(
        id: id,
        name: m['name'] as String,
        email: m['email'] as String,
        phone: (m['phone'] as String?) ?? '',
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['createdAt'] as int),
      );
}

class Account {
  Account({required this.usd, required this.holdings});
  final double usd;
  final Map<String, double> holdings;

  double amountOf(String symbol) => symbol == 'USD' ? usd : (holdings[symbol] ?? 0);

  Map<String, Object?> toMap() => {'usd': usd, 'holdings': holdings};

  factory Account.fromMap(Map<String, Object?> m) => Account(
        usd: (m['usd'] as num).toDouble(),
        holdings: {
          for (final e in ((m['holdings'] as Map?) ?? {}).entries) e.key as String: (e.value as num).toDouble(),
        },
      );
}

class TxRecord {
  TxRecord({
    required this.type,
    required this.symbol,
    required this.amount,
    required this.price,
    required this.total,
    required this.fee,
    required this.time,
    this.note = '',
  });
  final TxType type;
  final String symbol;
  final double amount;
  final double price;
  final double total;
  final double fee;
  final DateTime time;
  final String note;

  factory TxRecord.fromMap(Map<String, Object?> m) => TxRecord(
        type: TxType.values.byName(m['type'] as String),
        symbol: m['symbol'] as String,
        amount: (m['amount'] as num).toDouble(),
        price: (m['price'] as num).toDouble(),
        total: (m['total'] as num).toDouble(),
        fee: (m['fee'] as num).toDouble(),
        time: DateTime.fromMillisecondsSinceEpoch(m['time'] as int),
        note: (m['note'] as String?) ?? '',
      );
}
