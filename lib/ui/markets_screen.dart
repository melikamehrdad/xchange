import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/auth_service.dart';
import '../services/market_service.dart';
import '../services/wallet_service.dart';
import 'widgets/common.dart';

class MarketsScreen extends StatelessWidget {
  const MarketsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final market = context.watch<MarketService>();
    final wallet = context.watch<WalletService>();
    final user = context.watch<AuthService>().user;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Hello, ${user?.name.split(' ').first ?? ''}', style: const TextStyle(color: AppColors.mutedForeground)),
        const SizedBox(height: 4),
        const Text('Markets', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Portfolio value', style: TextStyle(color: AppColors.mutedForeground)),
                      const SizedBox(height: 4),
                      Text(fmtUsd(wallet.portfolioValue), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: () => context.go('/wallet'),
                  child: const Text('Deposit'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Card(
          child: Column(
            children: [
              for (var i = 0; i < coins.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _CoinRow(coin: coins[i], market: market),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CoinRow extends StatelessWidget {
  const _CoinRow({required this.coin, required this.market});
  final Coin coin;
  final MarketService market;

  @override
  Widget build(BuildContext context) {
    final change = market.changePct(coin.symbol);
    final up = change >= 0;
    return InkWell(
      onTap: () => context.go('/trade?symbol=${coin.symbol}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            CoinAvatar(coin.symbol),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(coin.symbol, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  Text(coin.name, style: const TextStyle(color: AppColors.mutedForeground, fontSize: 13)),
                ],
              ),
            ),
            SizedBox(width: 90, height: 32, child: _Spark(market.history(coin.symbol, 60), up)),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(fmtUsd(market.priceOf(coin.symbol)), style: const TextStyle(fontWeight: FontWeight.w600)),
                ChangeText(change, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Spark extends StatelessWidget {
  const _Spark(this.data, this.up);
  final List<double> data;
  final bool up;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SparkPainter(data, up ? AppColors.up : AppColors.down));
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.data, this.color);
  final List<double> data;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = data.reduce((a, b) => a < b ? a : b);
    final hi = data.reduce((a, b) => a > b ? a : b);
    final range = (hi - lo) == 0 ? 1 : hi - lo;
    final path = Path();
    for (var i = 0; i < data.length; i++) {
      final x = i / (data.length - 1) * size.width;
      final y = size.height - (data[i] - lo) / range * size.height;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.data != data || old.color != color;
}
