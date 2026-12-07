import 'package:flutter/foundation.dart';
import '../core/api/api_service.dart';
import '../core/api/auth_api_service.dart';
import '../core/api/user_api_service.dart';
import '../data/models.dart';

class AuthException implements Exception {
  AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AuthService extends ChangeNotifier {
  AuthService(this.api) {
    api.onUnauthorized = () {
      _user = null;
      notifyListeners();
    };
  }
  final ApiService api;
  AppUser? _user;
  AppUser? get user => _user;
  bool get isLoggedIn => _user != null;

  AppUser _fromJson(Map<String, dynamic> value) => AppUser(
    id: value['id'].toString(),
    name: value['name'] as String,
    email: value['email'] as String,
    phone: value['phone'] as String,
    createdAt: DateTime.parse(value['created_at'] as String),
  );

  Future<void> restore() async {
    try {
      await api.restore();
      if (!api.hasSession) return;
      _user = _fromJson(await UserApiService(api).me());
    } on ApiException catch (e) {
      if (e.status != 401) rethrow;
    }
  }

  Future<void> _signIn(Future<Map<String, dynamic>> Function() action) async {
    try {
      final result = await action();
      await api.setSession(result);
      _user = _fromJson(result['user'] as Map<String, dynamic>);
      notifyListeners();
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<void> login(String email, String password) =>
      _signIn(() => AuthApiService(api).login(email, password));
  Future<void> register(String name, String email, String password) =>
      _signIn(() => AuthApiService(api).register(name, email, password));

  Future<void> logout() async {
    try {
      await AuthApiService(api).logout();
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
    await api.clearSession();
    _user = null;
    notifyListeners();
  }

  Future<void> updateProfile({
    required String name,
    required String phone,
  }) async {
    try {
      _user = _fromJson(await UserApiService(api).update(name, phone));
      notifyListeners();
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<void> changePassword(String current, String next) async {
    try {
      await UserApiService(api).password(current, next);
      await api.clearSession();
      _user = null;
      notifyListeners();
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }
}
