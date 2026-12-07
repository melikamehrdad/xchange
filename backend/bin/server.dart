import 'dart:io';
import 'dart:math';
import 'dart:convert';

import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:xchange_backend/database/database.dart';
import 'package:xchange_backend/routes/api.dart';
import 'package:xchange_backend/services/auth_service.dart';
import 'package:xchange_backend/services/market_service.dart';
import 'package:xchange_backend/services/wallet_service.dart';

Future<void> main() async {
  final data = Directory('data')..createSync(recursive: true);
  final directoryPermissions = await Process.run('chmod', ['700', data.path]);
  if (directoryPermissions.exitCode != 0) {
    throw StateError(
      'Unable to secure data directory: ${directoryPermissions.stderr}',
    );
  }
  final keyFile = File('${data.path}/jwt.key');
  if (!keyFile.existsSync()) {
    final random = Random.secure();
    final key = base64Url.encode(List.generate(32, (_) => random.nextInt(256)));
    keyFile.writeAsStringSync(key, flush: true);
    final result = await Process.run('chmod', ['600', keyFile.path]);
    if (result.exitCode != 0)
      throw StateError('Unable to secure JWT key: ${result.stderr}');
  }
  final key = keyFile.readAsStringSync().trim();
  if (key.length < 32) throw StateError('JWT key is too short');
  final database = ExchangeDatabase.open('${data.path}/exchange.db');
  final databasePermissions = await Process.run('chmod', [
    '600',
    '${data.path}/exchange.db',
  ]);
  if (databasePermissions.exitCode != 0) {
    database.close();
    throw StateError(
      'Unable to secure database: ${databasePermissions.stderr}',
    );
  }
  final auth = AuthService(database, key);
  final market = SimulatedPriceProvider(database);
  final api = ExchangeApi(auth, market, WalletService(database, market, auth));
  final host = Platform.environment['XCHANGE_BIND'] ?? '127.0.0.1';
  final server = await shelf_io.serve(api.handler, host, 8080);
  print(
    'Xchange demo API listening on http://${server.address.address}:${server.port}',
  );
  print('Simulated financial operations only. Never use real funds.');
}
