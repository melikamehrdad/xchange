import 'package:intl/intl.dart';

final _usd = NumberFormat.currency(symbol: '\$', decimalDigits: 2);
final _usdSmall = NumberFormat.currency(symbol: '\$', decimalDigits: 4);
final _dateTime = DateFormat('MMM d, yyyy HH:mm');

String fmtUsd(double v) => v.abs() < 1 && v != 0 ? _usdSmall.format(v) : _usd.format(v);

String fmtAmount(double v) {
  final s = v.toStringAsFixed(8);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

String fmtPct(double v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(2)}%';

String fmtDate(DateTime d) => _dateTime.format(d);
