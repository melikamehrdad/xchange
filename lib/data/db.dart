import 'package:sembast/sembast.dart';

import 'db_factory_stub.dart'
    if (dart.library.js_interop) 'db_factory_web.dart'
    if (dart.library.io) 'db_factory_io.dart';

/// Local database (sembast: IndexedDB on web, file on mobile/desktop).
class AppDb {
  AppDb._(this.db);
  final Database db;

  final users = stringMapStoreFactory.store('users');
  final accounts = stringMapStoreFactory.store('accounts');
  final transactions = intMapStoreFactory.store('transactions');
  final prices = stringMapStoreFactory.store('prices');
  final meta = StoreRef<String, String>('meta');

  static Future<AppDb> open() async => AppDb._(await openDatabase('xchange.db'));
}
