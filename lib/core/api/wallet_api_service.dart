import 'api_service.dart';

class WalletApiService {
  WalletApiService(this.api);
  final ApiService api;
  Future<List<dynamic>> assets() async =>
      await api.request('GET', '/api/wallet/assets') as List<dynamic>;
  Future<List<dynamic>> transactions() async =>
      await api.request('GET', '/api/wallet/transactions') as List<dynamic>;
  Future<void> deposit(String symbol, String amount, String key) async =>
      api.request(
        'POST',
        '/api/wallet/deposit',
        body: {'symbol': symbol, 'amount': amount},
        idempotencyKey: key,
      );
  Future<void> withdraw(
    String symbol,
    String amount,
    String destination,
    String key,
  ) async => api.request(
    'POST',
    '/api/wallet/withdraw',
    body: {'symbol': symbol, 'amount': amount, 'destination': destination},
    idempotencyKey: key,
  );
}
