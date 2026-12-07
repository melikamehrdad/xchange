import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/models.dart';

class PriceChart extends StatelessWidget {
  const PriceChart({super.key, required this.data, this.height = 280});
  final List<double> data;
  final double height;

  @override
  Widget build(BuildContext context) {
    final up = data.last >= data.first;
    final color = up ? AppColors.up : AppColors.down;
    final minY = data.reduce((a, b) => a < b ? a : b);
    final maxY = data.reduce((a, b) => a > b ? a : b);
    final pad = (maxY - minY) * 0.1 + 1e-9;
    return SizedBox(
      height: height,
      child: LineChart(
        duration: Duration.zero,
        LineChartData(
          minY: minY - pad,
          maxY: maxY + pad,
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.border, strokeWidth: 0.5),
          ),
          borderData: FlBorderData(show: false),
          titlesData: const FlTitlesData(show: false),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => AppColors.muted,
              getTooltipItems: (spots) => spots
                  .map((s) => LineTooltipItem(s.y.toStringAsFixed(s.y < 1 ? 4 : 2),
                      const TextStyle(color: AppColors.foreground, fontWeight: FontWeight.w600)))
                  .toList(),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (var i = 0; i < data.length; i++) FlSpot(i.toDouble(), data[i])],
              isCurved: true,
              curveSmoothness: 0.15,
              color: color,
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [color.withValues(alpha: 0.25), color.withValues(alpha: 0)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CoinAvatar extends StatelessWidget {
  const CoinAvatar(this.symbol, {super.key, this.size = 40});
  final String symbol;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isUsd = symbol == 'USD';
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary.withValues(alpha: 0.15),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
      ),
      child: Text(
        isUsd ? '\$' : symbol.substring(0, symbol.length > 3 ? 3 : symbol.length),
        style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: size * 0.3),
      ),
    );
  }
}

class ChangeText extends StatelessWidget {
  const ChangeText(this.pct, {super.key, this.style});
  final double pct;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final up = pct >= 0;
    return Text(
      '${up ? '▲' : '▼'} ${pct.abs().toStringAsFixed(2)}%',
      style: (style ?? const TextStyle()).copyWith(
        color: up ? AppColors.up : AppColors.down,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

String coinName(String symbol) => symbol == 'USD' ? 'US Dollar' : coinOf(symbol).name;
