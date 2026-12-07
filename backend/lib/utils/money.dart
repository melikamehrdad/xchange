const scale = 100000000;
final _limit = BigInt.from(9223372036854775807);

class InputException implements Exception {
  InputException(this.message, [this.status = 400]);
  final String message;
  final int status;
}

int parseAmount(Object? value) {
  if (value is! String || !RegExp(r'^\d+(\.\d{1,8})?$').hasMatch(value)) {
    throw InputException(
      'Amount must be a decimal string with at most 8 decimal places',
    );
  }
  final parts = value.split('.');
  final units =
      BigInt.parse(parts[0]) * BigInt.from(scale) +
      BigInt.parse(parts.length == 2 ? parts[1].padRight(8, '0') : '0');
  if (units <= BigInt.zero || units > _limit)
    throw InputException('Amount is out of range');
  return units.toInt();
}

String formatAmount(int value) {
  final sign = value < 0 ? '-' : '';
  final n = BigInt.from(value).abs();
  final whole = n ~/ BigInt.from(scale);
  final fraction = (n % BigInt.from(scale))
      .toString()
      .padLeft(8, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return '$sign$whole${fraction.isEmpty ? '' : '.$fraction'}';
}

int checked(BigInt value) {
  if (value < -_limit || value > _limit)
    throw InputException('Amount is out of range');
  return value.toInt();
}

// All products and fees round down to the smallest 1e-8 unit.
int multiply(int a, int b) =>
    checked(BigInt.from(a) * BigInt.from(b) ~/ BigInt.from(scale));
int divide(int a, int b) =>
    checked(BigInt.from(a) * BigInt.from(scale) ~/ BigInt.from(b));
int feeFor(int amount) => amount ~/ 1000;
