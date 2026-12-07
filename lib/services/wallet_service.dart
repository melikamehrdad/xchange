import 'package:flutter/foundation.dart';
import '../core/api/api_service.dart';
import '../core/api/trading_api_service.dart';
import '../core/api/wallet_api_service.dart';
import '../data/models.dart';
import 'market_service.dart';

class TradeException implements Exception {
  TradeException(this.message);
  final String message;
  @override
  String toString() => message;
}

class WalletService extends ChangeNotifier {
  WalletService(this.api, this._market);
  final ApiService api;
  final MarketService _market;
  static const feeRate = 0.001;
  static const withdrawFeeUsd = 1.0;
  String? _userId;
  int _revision = 0;
  Account _account = Account(usd: 0, holdings: {});
  Map<String, String> _exactBalances = {};
  List<TxRecord> _txs = [];
  bool loading = false;
  String? error;
  Account get account => _account;
  String amountTextOf(String symbol) => _exactBalances[symbol] ?? '0';
  List<TxRecord> get transactions => _txs;
  double get portfolioValue =>
      _account.usd +
      _account.holdings.entries.fold(
        0.0,
        (s, e) => s + e.value * _market.priceOf(e.key),
      );

  Future<void> bind(AppUser? user) async {
    _revision++;
    _userId = user?.id;
    _account = Account(usd: 0, holdings: {});
    _exactBalances = {};
    _txs = [];
    error = null;
    if (user == null) {
      loading = false;
      notifyListeners();
      return;
    }
    await refresh();
  }

  Future<void> refresh() async {
    final id = _userId;
    if (id == null) return;
    final revision = ++_revision;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final client = WalletApiService(api);
      final results = await Future.wait([
        client.assets(),
        client.transactions(),
      ]);
      if (_userId != id || _revision != revision) return;
      final holdings = <String, double>{};
      final exact = <String, String>{};
      var usd = 0.0;
      for (final raw in results[0]) {
        final item = raw as Map<String, dynamic>;
        final symbol = item['symbol'] as String;
        final balance = item['balance'] as String;
        exact[symbol] = balance;
        final value = double.parse(balance);
        if (symbol == 'USD') {
          usd = value;
        } else {
          holdings[symbol] = value;
        }
      }
      _account = Account(usd: usd, holdings: holdings);
      _exactBalances = exact;
      _txs = results[1].map((raw) {
        final item = raw as Map<String, dynamic>;
        return TxRecord(
          type: TxType.values.byName(item['type'] as String),
          symbol: item['asset_symbol'] as String,
          amount: double.parse(item['amount'] as String),
          price: double.parse(item['price'] as String),
          total: double.parse(item['total'] as String),
          fee: double.parse(item['fee'] as String),
          time: DateTime.parse(item['created_at'] as String).toLocal(),
          note: item['note'] as String,
        );
      }).toList();
    } catch (e) {
      if (_userId == id && _revision == revision) {
        error = 'Unable to load wallet: $e';
      }
    } finally {
      if (_userId == id && _revision == revision) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _perform(Future<void> Function() action) async {
    try {
      await action();
      await refresh();
    } on ApiException catch (e) {
      throw TradeException(e.message);
    }
  }

  Future<void> buy(String symbol, String amount, String key) =>
      _perform(() => TradingApiService(api).trade('buy', symbol, amount, key));
  Future<void> sell(String symbol, String amount, String key) =>
      _perform(() => TradingApiService(api).trade('sell', symbol, amount, key));
  Future<void> deposit(String symbol, String amount, String key) =>
      _perform(() => WalletApiService(api).deposit(symbol, amount, key));
  Future<void> withdraw(
    String symbol,
    String amount,
    String key, {
    required String destination,
  }) => _perform(
    () => WalletApiService(api).withdraw(symbol, amount, destination, key),
  );
}
