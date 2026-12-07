import 'api_service.dart';

class TradingApiService {
  TradingApiService(this.api);
  final ApiService api;
  Future<void> trade(
    String side,
    String symbol,
    String amount,
    String key,
  ) async => api.request(
    'POST',
    '/api/trades/$side',
    body: {'symbol': symbol, side == 'buy' ? 'spend' : 'quantity': amount},
    idempotencyKey: key,
  );
}
