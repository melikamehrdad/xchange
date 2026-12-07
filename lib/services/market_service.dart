import 'dart:async';
import 'package:flutter/foundation.dart';
import '../core/api/markets_api_service.dart';
import '../data/models.dart';

class MarketService extends ChangeNotifier {
  MarketService(this.api);
  final MarketsApiService api;
  static const maxPoints = 240;
  final Map<String, double> _prices = {};
  final Map<String, Map<String, List<double>>> _history = {};
  Timer? _timer;
  String? error;

  Future<void> start() async {
    await refresh();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _periodicRefresh(),
    );
  }

  Future<void> _periodicRefresh() async {
    try {
      await refresh();
    } catch (e) {
      error = 'Market data unavailable: $e';
      notifyListeners();
    }
  }

  Future<void> retry() => _periodicRefresh();

  Future<void> refresh() async {
    final markets = await api.markets();
    final histories = await Future.wait([
      for (final coin in coins)
        for (final range in ['1H', '4H', '1D']) api.candles(coin.symbol, range),
    ]);
    final prices = <String, double>{};
    for (final raw in markets) {
      final item = raw as Map<String, dynamic>;
      prices[item['symbol'] as String] = double.parse(
        item['current_price'] as String,
      );
    }
    if (coins.any((c) => !prices.containsKey(c.symbol))) {
      throw StateError('Backend returned incomplete markets');
    }
    final next = <String, Map<String, List<double>>>{};
    var index = 0;
    for (final coin in coins) {
      next[coin.symbol] = {};
      for (final range in ['1H', '4H', '1D']) {
        final points = histories[index++]
            .map(
              (e) =>
                  double.parse((e as Map<String, dynamic>)['close'] as String),
            )
            .toList();
        if (points.length < 2) {
          throw StateError('Backend returned insufficient market data');
        }
        next[coin.symbol]![range] = points;
      }
    }
    _prices
      ..clear()
      ..addAll(prices);
    _history
      ..clear()
      ..addAll(next);
    error = null;
    notifyListeners();
  }

  double priceOf(String symbol) => symbol == 'USD' ? 1 : _prices[symbol]!;
  List<double> history(String symbol, [int points = maxPoints]) =>
      _history[symbol]![points <= 30
          ? '1H'
          : points <= 120
          ? '4H'
          : '1D']!;
  double changePct(String symbol, [int points = maxPoints]) {
    final h = history(symbol, points);
    return (h.last - h.first) / h.first * 100;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
