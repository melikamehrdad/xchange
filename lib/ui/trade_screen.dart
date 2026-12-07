import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/market_service.dart';
import '../services/wallet_service.dart';
import 'widgets/common.dart';

class TradeScreen extends StatefulWidget {
  const TradeScreen({
    super.key,
    required this.initialSymbol,
    this.initialSell = false,
  });
  final String initialSymbol;
  final bool initialSell;

  @override
  State<TradeScreen> createState() => _TradeScreenState();
}

class _TradeScreenState extends State<TradeScreen> {
  late String _symbol = coins.any((c) => c.symbol == widget.initialSymbol)
      ? widget.initialSymbol
      : 'BTC';
  late bool _sell = widget.initialSell;
  int _range = 120;
  final _amount = TextEditingController();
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

  double get _value => double.tryParse(_amount.text.trim()) ?? 0;

  Future<void> _submit() async {
    final wallet = context.read<WalletService>();
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      if (_sell) {
        await wallet.sell(
          _symbol,
          _amount.text.trim(),
          _requestKey ??= _newKey(),
        );
      } else {
        await wallet.buy(
          _symbol,
          _amount.text.trim(),
          _requestKey ??= _newKey(),
        );
      }
      if (!mounted) return;
      _amount.clear();
      _requestKey = null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_sell ? 'Sold $_symbol' : 'Bought $_symbol')),
      );
    } on TradeException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final market = context.watch<MarketService>();
    final wallet = context.watch<WalletService>();
    final price = market.priceOf(_symbol);
    final held = wallet.account.amountOf(_symbol);
    final wide = MediaQuery.sizeOf(context).width >= 900;

    final chart = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CoinAvatar(_symbol),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${coinName(_symbol)} · $_symbol/USD',
                        style: const TextStyle(
                          color: AppColors.mutedForeground,
                        ),
                      ),
                      Text(
                        fmtUsd(price),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                ChangeText(market.changePct(_symbol, _range)),
              ],
            ),
            const SizedBox(height: 12),
            PriceChart(
              data: market.history(_symbol, _range),
              height: wide ? 380 : 240,
            ),
            const SizedBox(height: 8),
            Center(
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 30, label: Text('1H')),
                  ButtonSegment(value: 120, label: Text('4H')),
                  ButtonSegment(value: 240, label: Text('1D')),
                ],
                selected: {_range},
                onSelectionChanged: (s) => setState(() => _range = s.first),
              ),
            ),
          ],
        ),
      ),
    );

    final estimate = _sell
        ? _value * price * (1 - WalletService.feeRate)
        : (_value / (1 + WalletService.feeRate)) / price;
    final form = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('Buy')),
                ButtonSegment(value: true, label: Text('Sell')),
              ],
              selected: {_sell},
              onSelectionChanged: _busy
                  ? null
                  : (s) => setState(() {
                      _sell = s.first;
                      _error = null;
                      _amount.clear();
                      _requestKey = null;
                    }),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              enabled: !_busy,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() => _requestKey = null),
              decoration: InputDecoration(
                labelText: _sell ? 'Amount ($_symbol)' : 'Spend (USD)',
                suffix: TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _amount.text = wallet.amountTextOf(
                            _sell ? _symbol : 'USD',
                          );
                          _requestKey = null;
                        }),
                  child: const Text('MAX'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Available: ${_sell ? '${fmtAmount(held)} $_symbol' : fmtUsd(wallet.account.usd)}',
              style: const TextStyle(
                color: AppColors.mutedForeground,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            _line(
              'You ${_sell ? 'receive' : 'get'}',
              _sell ? fmtUsd(estimate) : '${fmtAmount(estimate)} $_symbol',
            ),
            _line(
              'Fee',
              '${(WalletService.feeRate * 100).toStringAsFixed(1)}%',
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.down)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _sell ? AppColors.down : AppColors.up,
                foregroundColor: _sell ? Colors.white : AppColors.onPrimary,
              ),
              onPressed: _busy ? null : _submit,
              child: Text('${_sell ? 'Sell' : 'Buy'} $_symbol'),
            ),
          ],
        ),
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Trade',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: coins.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) => ChoiceChip(
              label: Text(coins[i].symbol),
              selected: coins[i].symbol == _symbol,
              onSelected: _busy
                  ? null
                  : (_) => setState(() {
                      _symbol = coins[i].symbol;
                      _amount.clear();
                      _error = null;
                      _requestKey = null;
                    }),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: chart),
              const SizedBox(width: 16),
              Expanded(flex: 2, child: form),
            ],
          )
        else ...[
          chart,
          const SizedBox(height: 16),
          form,
        ],
      ],
    );
  }

  Widget _line(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(k, style: const TextStyle(color: AppColors.mutedForeground)),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}
