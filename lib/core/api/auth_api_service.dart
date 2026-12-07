import 'api_service.dart';

class AuthApiService {
  AuthApiService(this.api);
  final ApiService api;

  Future<Map<String, dynamic>> login(String email, String password) async =>
      await api.request(
            'POST',
            '/api/auth/login',
            body: {'email': email, 'password': password},
            authenticated: false,
          )
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> register(
    String name,
    String email,
    String password,
  ) async =>
      await api.request(
            'POST',
            '/api/auth/register',
            body: {'name': name, 'email': email, 'password': password},
            authenticated: false,
          )
          as Map<String, dynamic>;
  Future<void> logout() async => api.request('POST', '/api/auth/logout');
}
