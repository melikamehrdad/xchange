# Xchange local API

From this directory run `dart pub get` then `dart run bin/server.dart`. SQLite schema version 1 and seed assets are created automatically in `data/exchange.db`; the signing key is created in `data/jwt.key`. The data directory and files are restricted to the owner. Do not publish or share either file. Back them up together if you need to preserve local sessions. Run tests with `dart test`.

The API listens on `127.0.0.1:8080` by default. See the [project README](../README.md) for Flutter and emulator setup and LAN security warnings. Requests and responses are JSON. Amounts, prices and fees are **decimal strings**, not JSON numbers, with at most eight decimal places. Errors are `{"error":"..."}` with an HTTP error status.

## Example requests

Register and copy `access_token` and `refresh_token` from the response:

```sh
curl -sS http://localhost:8080/api/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"name":"Demo User","email":"demo@example.test","password":"example-password"}'
```

Subsequent examples use a token copied into an environment variable, `TOKEN`. Do not use a real password or put sensitive tokens in shared shell history.

```sh
TOKEN='<access_token>'
curl -sS http://localhost:8080/api/users/me -H "Authorization: Bearer $TOKEN"
curl -sS http://localhost:8080/api/markets
curl -sS 'http://localhost:8080/api/markets/BTC/candles?range=1H'
curl -sS http://localhost:8080/api/wallet/assets -H "Authorization: Bearer $TOKEN"
curl -sS http://localhost:8080/api/wallet/deposit \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: demo-deposit-001' -d '{"symbol":"USD","amount":"1000"}'
curl -sS http://localhost:8080/api/trades/buy \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: demo-buy-001' -d '{"symbol":"BTC","spend":"100"}'
curl -sS http://localhost:8080/api/trades/sell \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: demo-sell-001' -d '{"symbol":"BTC","quantity":"0.0001"}'
curl -sS http://localhost:8080/api/wallet/withdraw \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: demo-withdraw-001' \
  -d '{"symbol":"USD","amount":"10","destination":"simulated"}'
curl -sS http://localhost:8080/api/wallet/transactions -H "Authorization: Bearer $TOKEN"
curl -sS http://localhost:8080/api/trades/history -H "Authorization: Bearer $TOKEN"
```

`POST /api/auth/login` takes `email` and `password`. `POST /api/auth/refresh` takes `{"refresh_token":"..."}` and rotates the refresh token; replace the old one with the returned value. `POST /api/auth/logout` revokes the authenticated session. Access tokens expire after 15 minutes; refresh sessions expire after 30 days. `PATCH /api/users/me` takes `name` and `phone`; `PATCH /api/users/me/password` takes `current_password` and `new_password`, revoking all sessions. All user, wallet and trade endpoints require the bearer token.

Other read endpoints: `GET /api/markets/:symbol`, `GET /api/markets/:symbol/candles?range=1H` (also `4H`, `1D`), and `GET /api/wallet`. Symbols: USD, BTC, ETH, BNB, SOL, XRP, ADA, DOGE; only the seven cryptocurrencies can be traded. Deposit and withdrawal are simulated, and `destination` is only a demo label.

## Engineering decisions

* SQLite foreign keys are enabled. Schema initialization uses `user_version`; new, unsupported versions fail explicitly. Users own separate wallets and requests derive user identity from a validated JWT and active session.
* Argon2id uses a per-password random salt, 19 MiB, two iterations and one lane. Refresh tokens are random, stored server-side only as SHA-256 hashes, rotated on refresh and revoked at logout. This local HTTP demo is not hardened for hostile networks.
* The simulation price provider is independent of wallet/trading logic. Candles are deterministic simulated samples; they are not historical market data.
* SQLite integer values use 10^-8 units for balances, prices, fees and totals. Multiplication and division use `BigInt` intermediates and round down to the smallest unit; excess precision and overflow are rejected. The trading fee is 0.1% of gross USD value rounded down. A buy can specify `quantity` or a maximum USD `spend` including the fee. The rounded quantity and fee can leave a small amount of the budget unspent. Selling returns gross less fee. A USD withdrawal additionally debits $1.
* Each operation runs inside `BEGIN IMMEDIATE` and commits balance changes, a transaction and signed ledger entries together. Trades also create a trade row. Insufficient balances and failures roll back. Each ledger entry explains a change to a user's asset balance; this is a user-balance audit ledger, **not** a full double-entry general ledger.
* `Idempotency-Key` is required for trades and supported for transfers. Reusing the same key and request returns the original result; reusing it for different input returns 409. Clients should retain a key when retrying after an uncertain network result and check transaction history before initiating a new operation.
