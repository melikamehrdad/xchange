import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class ApiService {
  ApiService() : baseUrl = _baseUrl();
  final String baseUrl;
  final _client = http.Client();
  final _storage = const FlutterSecureStorage();
  String? _access;
  String? _refresh;
  Future<void>? _refreshing;
  VoidCallback? onUnauthorized;
  bool get hasSession => _access != null;

  static String _baseUrl() {
    const override = String.fromEnvironment('API_BASE_URL');
    if (override.isNotEmpty) return override;
    if (kIsWeb) return 'http://localhost:8080';
    return defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:8080'
        : 'http://127.0.0.1:8080';
  }

  Future<void> restore() async {
    if (kIsWeb) return;
    _refresh = await _storage.read(key: 'refresh_token');
    if (_refresh != null) await _refreshSession();
  }

  Future<void> setSession(Map<String, dynamic> session) async {
    _access = session['access_token'] as String;
    _refresh = session['refresh_token'] as String;
    if (!kIsWeb) await _storage.write(key: 'refresh_token', value: _refresh);
  }

  Future<void> clearSession() async {
    _access = null;
    _refresh = null;
    if (!kIsWeb) await _storage.delete(key: 'refresh_token');
  }

  Future<void> _refreshSession() async {
    final token = _refresh;
    if (token == null) throw ApiException('Please sign in again', 401);
    try {
      final result = await request(
        'POST',
        '/api/auth/refresh',
        body: {'refresh_token': token},
        authenticated: false,
      );
      await setSession(result as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.status == 401) {
        await clearSession();
        onUnauthorized?.call();
      }
      rethrow;
    }
  }

  Future<dynamic> request(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
    String? idempotencyKey,
  }) async {
    Future<http.Response> send() async {
      final request = http.Request(method, Uri.parse('$baseUrl$path'));
      request.headers.addAll({
        'content-type': 'application/json',
        if (authenticated && _access != null)
          'authorization': 'Bearer $_access',
        'idempotency-key': ?idempotencyKey,
      });
      if (body != null) request.body = jsonEncode(body);
      try {
        return await http.Response.fromStream(
          await _client.send(request).timeout(const Duration(seconds: 15)),
        );
      } on http.ClientException {
        throw ApiException(
          'Cannot connect to the backend at $baseUrl. If submitting an operation, its outcome may be unknown; retry unchanged or check history.',
        );
      } on TimeoutException {
        throw ApiException(
          'Backend request timed out; its outcome may be unknown',
        );
      }
    }

    var response = await send();
    if (authenticated && response.statusCode == 401 && _refresh != null) {
      _refreshing ??= _refreshSession();
      try {
        await _refreshing;
      } finally {
        _refreshing = null;
      }
      response = await send();
    }
    if (authenticated && response.statusCode == 401) {
      await clearSession();
      onUnauthorized?.call();
    }
    dynamic data;
    try {
      data = jsonDecode(response.body);
    } on FormatException {
      throw ApiException('Invalid response from backend', response.statusCode);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        data is Map && data['error'] is String
            ? data['error'] as String
            : 'Backend request failed',
        response.statusCode,
      );
    }
    return data;
  }
}
