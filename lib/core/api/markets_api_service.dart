import 'api_service.dart';

class MarketsApiService {
  MarketsApiService(this.api);
  final ApiService api;
  Future<List<dynamic>> markets() async =>
      await api.request('GET', '/api/markets', authenticated: false)
          as List<dynamic>;
  Future<List<dynamic>> candles(String symbol, String range) async =>
      await api.request(
            'GET',
            '/api/markets/$symbol/candles?range=$range',
            authenticated: false,
          )
          as List<dynamic>;
}
