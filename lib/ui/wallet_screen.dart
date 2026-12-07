import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/market_service.dart';
import '../services/wallet_service.dart';
import 'widgets/common.dart';

class WalletScreen extends StatelessWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final market = context.watch<MarketService>();
    final wallet = context.watch<WalletService>();
    final acc = wallet.account;
    final assets = ['USD', ...coins.map((c) => c.symbol)];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Wallet',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Total balance',
                  style: TextStyle(color: AppColors.mutedForeground),
                ),
                const SizedBox(height: 4),
                Text(
                  fmtUsd(wallet.portfolioValue),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.south_west),
                        label: const Text('Deposit'),
                        onPressed: () =>
                            showTransferSheet(context, deposit: true),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.north_east),
                        label: const Text('Withdraw'),
                        onPressed: () =>
                            showTransferSheet(context, deposit: false),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Assets',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              for (var i = 0; i < assets.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _AssetRow(
                  symbol: assets[i],
                  amount: acc.amountOf(assets[i]),
                  price: market.priceOf(assets[i]),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'History',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        if (wallet.transactions.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'No transactions yet. Make a deposit to get started.',
                  style: TextStyle(color: AppColors.mutedForeground),
                ),
              ),
            ),
          )
        else
          Card(
            child: Column(
              children: [
                for (var i = 0; i < wallet.transactions.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _TxRow(wallet.transactions[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _AssetRow extends StatelessWidget {
  const _AssetRow({
    required this.symbol,
    required this.amount,
    required this.price,
  });
  final String symbol;
  final double amount;
  final double price;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: CoinAvatar(symbol),
      title: Text(symbol, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        coinName(symbol),
        style: const TextStyle(color: AppColors.mutedForeground),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            fmtUsd(amount * price),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text(
            symbol == 'USD' ? '' : '${fmtAmount(amount)} $symbol',
            style: const TextStyle(
              color: AppColors.mutedForeground,
              fontSize: 13,
            ),
          ),
        ],
      ),
      onTap: symbol == 'USD' ? null : () => context.go('/trade?symbol=$symbol'),
    );
  }
}

class _TxRow extends StatelessWidget {
  const _TxRow(this.tx);
  final TxRecord tx;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (tx.type) {
      TxType.buy => ('Bought', Icons.add_circle_outline, AppColors.up),
      TxType.sell => ('Sold', Icons.remove_circle_outline, AppColors.down),
      TxType.deposit => ('Deposit', Icons.south_west, AppColors.up),
      TxType.withdraw => ('Withdrawal', Icons.north_east, AppColors.down),
    };
    final incoming = tx.type == TxType.buy || tx.type == TxType.deposit;
    final amountText = tx.symbol == 'USD'
        ? fmtUsd(tx.amount)
        : '${fmtAmount(tx.amount)} ${tx.symbol}';
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(
        '$label ${tx.symbol}',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        [fmtDate(tx.time), if (tx.note.isNotEmpty) tx.note].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: AppColors.mutedForeground, fontSize: 13),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${incoming ? '+' : '-'}$amountText',
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
          if (tx.symbol != 'USD' ||
              tx.type == TxType.buy ||
              tx.type == TxType.sell)
            Text(
              fmtUsd(tx.total),
              style: const TextStyle(
                color: AppColors.mutedForeground,
                fontSize: 13,
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> showTransferSheet(BuildContext context, {required bool deposit}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card,
    constraints: const BoxConstraints(maxWidth: 520),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _TransferForm(
        deposit: deposit,
        wallet: context.read<WalletService>(),
      ),
    ),
  );
}

class _TransferForm extends StatefulWidget {
  const _TransferForm({required this.deposit, required this.wallet});
  final bool deposit;
  final WalletService wallet;

  @override
  State<_TransferForm> createState() => _TransferFormState();
}

class _TransferFormState extends State<_TransferForm> {
  String _symbol = 'USD';
  final _amount = TextEditingController();
  final _dest = TextEditingController();
  String? _error;
  bool _busy = false;
  String? _requestKey;

  String _newKey() {
    final random = Random.secure();
    return List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.deposit) {
        await widget.wallet.deposit(
          _symbol,
          _amount.text.trim(),
          _requestKey ??= _newKey(),
        );
      } else {
        await widget.wallet.withdraw(
          _symbol,
          _amount.text.trim(),
          _requestKey ??= _newKey(),
          destination: _dest.text,
        );
      }
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.deposit
                ? 'Simulated deposit completed'
                : 'Simulated withdrawal completed',
          ),
        ),
      );
    } on TradeException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isUsd = _symbol == 'USD';
    final assets = ['USD', ...coins.map((c) => c.symbol)];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.deposit ? 'Deposit' : 'Withdraw',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _symbol,
            decoration: const InputDecoration(labelText: 'Asset'),
            items: [
              for (final s in assets)
                DropdownMenuItem(value: s, child: Text('$s · ${coinName(s)}')),
            ],
            onChanged: _busy
                ? null
                : (v) => setState(() {
                    _symbol = v!;
                    _error = null;
                    _requestKey = null;
                  }),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            enabled: !_busy,
            onChanged: (_) => _requestKey = null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Amount ($_symbol)'),
          ),
          const SizedBox(height: 16),
          if (!widget.deposit)
            TextField(
              controller: _dest,
              enabled: !_busy,
              onChanged: (_) => _requestKey = null,
              decoration: const InputDecoration(
                labelText: 'Simulated destination (no real transfer)',
              ),
            ),
          const Text(
            'Simulation only: no real money or blockchain transfers.',
            style: TextStyle(color: AppColors.mutedForeground, fontSize: 13),
          ),
          if (!widget.deposit && isUsd)
            Text(
              'Fee: ${fmtUsd(WalletService.withdrawFeeUsd)}',
              style: const TextStyle(
                color: AppColors.mutedForeground,
                fontSize: 13,
              ),
            ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.down)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(
              _busy
                  ? 'Processing...'
                  : widget.deposit
                  ? 'Confirm deposit'
                  : 'Confirm withdrawal',
            ),
          ),
        ],
      ),
    );
  }
}
