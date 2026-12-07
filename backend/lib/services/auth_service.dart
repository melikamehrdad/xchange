import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' show Argon2id;
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';

import '../database/database.dart';
import '../utils/money.dart';

class AuthService {
  AuthService(this.database, this.secret);
  final ExchangeDatabase database;
  final String secret;
  final _argon = Argon2id(
    memory: 19456,
    parallelism: 1,
    iterations: 2,
    hashLength: 32,
  );
  final _random = Random.secure();

  String randomToken([int length = 32]) => base64Url
      .encode(List.generate(length, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  String _digest(String value) => sha256.convert(utf8.encode(value)).toString();

  Future<String> _hashPassword(String password, [List<int>? salt]) async {
    salt ??= List.generate(16, (_) => _random.nextInt(256));
    final key = await _argon.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    return '${base64Url.encode(salt)}:${base64Url.encode(await key.extractBytes())}';
  }

  Future<bool> _verifyPassword(String password, String stored) async {
    final parts = stored.split(':');
    if (parts.length != 2)
      throw StateError('Invalid password hash in database');
    final candidate = await _hashPassword(password, base64Url.decode(parts[0]));
    final a = utf8.encode(candidate);
    final b = utf8.encode(stored);
    var difference = a.length ^ b.length;
    for (var i = 0; i < a.length && i < b.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }

  String _email(Object? input) {
    if (input is! String ||
        input.length > 254 ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(input.trim())) {
      throw InputException('Enter a valid email address');
    }
    return input.trim().toLowerCase();
  }

  String _password(Object? input) {
    if (input is! String || input.length < 8 || input.length > 1024) {
      throw InputException('Password must be between 8 and 1024 characters');
    }
    return input;
  }

  Future<Map<String, Object?>> register(Map<String, dynamic> body) async {
    final email = _email(body['email']);
    final password = _password(body['password']);
    final name = body['name'];
    if (name is! String || name.trim().isEmpty || name.length > 120) {
      throw InputException('Enter a valid name');
    }
    final hash = await _hashPassword(password);
    return database.transaction(() {
      final db = database.db;
      if (db.select('SELECT id FROM users WHERE email = ?', [
        email,
      ]).isNotEmpty) {
        throw InputException('An account with this email already exists', 409);
      }
      final now = DateTime.now().toUtc().toIso8601String();
      db.execute(
        'INSERT INTO users(email,password_hash,name,created_at,updated_at) VALUES(?,?,?,?,?)',
        [email, hash, name.trim(), now, now],
      );
      return _newSession(db.lastInsertRowId);
    });
  }

  Future<Map<String, Object?>> login(Map<String, dynamic> body) async {
    final email = _email(body['email']);
    final password = _password(body['password']);
    final rows = database.db.select(
      'SELECT id,password_hash FROM users WHERE email = ?',
      [email],
    );
    if (rows.isEmpty ||
        !await _verifyPassword(
          password,
          rows.first['password_hash'] as String,
        )) {
      throw InputException('Invalid email or password', 401);
    }
    final id = rows.first['id'] as int;
    final verifiedHash = rows.first['password_hash'] as String;
    return database.transaction(() {
      final current = database.db.select(
        'SELECT password_hash FROM users WHERE id=?',
        [id],
      );
      if (current.isEmpty || current.first['password_hash'] != verifiedHash) {
        throw InputException('Invalid email or password', 401);
      }
      return _newSession(id);
    });
  }

  Map<String, Object?> _newSession(int userId) {
    final sid = randomToken();
    final refresh = randomToken();
    database.db.execute(
      'INSERT INTO sessions(id,user_id,refresh_hash,expires_at) VALUES(?,?,?,?)',
      [
        sid,
        userId,
        _digest(refresh),
        DateTime.now()
            .toUtc()
            .add(const Duration(days: 30))
            .millisecondsSinceEpoch,
      ],
    );
    return _tokens(userId, sid, refresh);
  }

  Map<String, Object?> _tokens(int userId, String sid, String refresh) => {
    'access_token': JWT(
      {'sid': sid},
      subject: '$userId',
      issuer: 'xchange-local',
    ).sign(SecretKey(secret), expiresIn: const Duration(minutes: 15)),
    'refresh_token': refresh,
    'user': user(userId),
  };

  Map<String, Object?> refresh(Object? token) {
    if (token is! String) throw InputException('Invalid refresh token', 401);
    return database.transaction(() {
      final db = database.db;
      final rows = db.select(
        'SELECT id,user_id FROM sessions WHERE refresh_hash=? AND revoked=0 AND expires_at>?',
        [_digest(token), DateTime.now().toUtc().millisecondsSinceEpoch],
      );
      if (rows.isEmpty) throw InputException('Invalid refresh token', 401);
      final row = rows.first;
      final replacement = randomToken();
      db.execute('UPDATE sessions SET refresh_hash=? WHERE id=?', [
        _digest(replacement),
        row['id'],
      ]);
      return _tokens(row['user_id'] as int, row['id'] as String, replacement);
    });
  }

  ({int userId, String sid}) authorize(String? header) {
    if (header == null || !header.startsWith('Bearer '))
      throw InputException('Authentication required', 401);
    final jwt = JWT.tryVerify(
      header.substring(7),
      SecretKey(secret),
      issuer: 'xchange-local',
    );
    final payload = jwt?.payload;
    final id = int.tryParse(jwt?.subject ?? '');
    if (jwt == null ||
        payload is! Map ||
        payload['sid'] is! String ||
        id == null) {
      throw InputException('Invalid or expired access token', 401);
    }
    final sid = payload['sid'] as String;
    final rows = database.db.select(
      'SELECT id FROM sessions WHERE id=? AND user_id=? AND revoked=0 AND expires_at>?',
      [sid, id, DateTime.now().toUtc().millisecondsSinceEpoch],
    );
    if (rows.isEmpty) throw InputException('Session expired', 401);
    return (userId: id, sid: sid);
  }

  void logout(String sid) =>
      database.db.execute('UPDATE sessions SET revoked=1 WHERE id=?', [sid]);

  Map<String, Object?> user(int id) {
    final rows = database.db.select(
      'SELECT id,email,name,phone,created_at,updated_at FROM users WHERE id=?',
      [id],
    );
    if (rows.isEmpty) throw InputException('User not found', 404);
    return Map<String, Object?>.from(rows.first);
  }

  Map<String, Object?> updateUser(int id, Map<String, dynamic> body) {
    final name = body['name'];
    final phone = body['phone'];
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > 120 ||
        phone is! String ||
        phone.length > 40) {
      throw InputException('Invalid name or phone');
    }
    database.db.execute(
      'UPDATE users SET name=?, phone=?, updated_at=? WHERE id=?',
      [name.trim(), phone.trim(), DateTime.now().toUtc().toIso8601String(), id],
    );
    return user(id);
  }

  Future<void> changePassword(int id, Map<String, dynamic> body) async {
    final current = body['current_password'];
    final next = _password(body['new_password']);
    if (current is! String)
      throw InputException('Current password is required');
    final row = database.db.select(
      'SELECT password_hash FROM users WHERE id=?',
      [id],
    ).first;
    if (!await _verifyPassword(current, row['password_hash'] as String)) {
      throw InputException('Current password is incorrect');
    }
    final hash = await _hashPassword(next);
    database.transaction(() {
      database.db.execute(
        'UPDATE users SET password_hash=?,updated_at=? WHERE id=? AND password_hash=?',
        [
          hash,
          DateTime.now().toUtc().toIso8601String(),
          id,
          row['password_hash'],
        ],
      );
      if (database.db.updatedRows != 1) {
        throw InputException(
          'Password was changed concurrently; sign in again',
          409,
        );
      }
      database.db.execute('UPDATE sessions SET revoked=1 WHERE user_id=?', [
        id,
      ]);
    });
  }
}
