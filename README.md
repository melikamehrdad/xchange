# Xchange

An educational Flutter + Dart exchange demo. **All prices, deposits, withdrawals and trades are simulated. Do not use real funds or real account details.** This is not a production exchange.

The Flutter UI calls a separate Shelf REST API. The Dart backend owns authentication, prices and financial calculations and persists users, balances, transactions, trades and ledger entries in SQLite. No cloud services are required.

## Run locally

Install Flutter (including Dart), then in a terminal:

```sh
cd backend
dart pub get
dart run bin/server.dart
```

The server creates `backend/data/exchange.db` and its signing key on first run and listens at `http://localhost:8080`. Leave it running. In another terminal, from the project root:

```sh
flutter pub get
flutter run -d chrome
```

The Flutter web app defaults to `http://localhost:8080`; iOS Simulator uses `http://127.0.0.1:8080` and Android Emulator uses `http://10.0.2.2:8080`. To override, use for example:

```sh
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080
```

For a physical device on the same trusted network, find your Mac's LAN address (e.g. `ipconfig getifaddr en0`), run the backend with `XCHANGE_BIND=0.0.0.0 dart run bin/server.dart`, and run Flutter with `--dart-define=API_BASE_URL=http://<mac-lan-ip>:8080`. Allow port 8080 through the Mac firewall if necessary. LAN access sends credentials and tokens over **unencrypted HTTP** and exposes the demo to the network: use only an isolated trusted network and stop the backend afterward. Local HTTP is enabled for development, not as a production security configuration. Web CORS accepts localhost and 127.0.0.1 origins only.

```sh
cd backend
dart analyze
dart test
```

From the project root, `flutter analyze` and `flutter build web` validate the app. See [backend/README.md](backend/README.md) for API examples, financial rules and design details.

## Data and sessions

The old client-side Sembast data is not migrated: create a new backend account and make a simulated deposit. Existing local files are not deleted. The backend SQLite database is authoritative; amounts are stored as fixed-point integers. The web client keeps tokens in memory only, so reloading requires signing in again; mobile refresh tokens use platform secure storage. Password changes revoke all sessions. The UI displays estimates; the backend determines the execution price and final amounts.

This demo does not include real payments, blockchain connectivity, order matching, live prices, rate limiting, account recovery, a hardened deployment, or a full double-entry accounting system.
