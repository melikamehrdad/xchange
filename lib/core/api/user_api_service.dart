import 'api_service.dart';

class UserApiService {
  UserApiService(this.api);
  final ApiService api;
  Future<Map<String, dynamic>> me() async =>
      await api.request('GET', '/api/users/me') as Map<String, dynamic>;
  Future<Map<String, dynamic>> update(String name, String phone) async =>
      await api.request(
            'PATCH',
            '/api/users/me',
            body: {'name': name, 'phone': phone},
          )
          as Map<String, dynamic>;
  Future<void> password(String current, String next) async => api.request(
    'PATCH',
    '/api/users/me/password',
    body: {'current_password': current, 'new_password': next},
  );
}
