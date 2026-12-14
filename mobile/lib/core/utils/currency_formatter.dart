/// Pure integer minor-unit currency formatting for EarnWell.
///
/// Avoids floating-point rounding drift by operating strictly on integer
/// centavos/cents.
abstract final class CurrencyFormatter {
  static const Map<String, String> currencySymbols = <String, String>{
    'PHP': '₱',
    'USD': r'$',
    'EUR': '€',
    'GBP': '£',
    'JPY': '¥',
    'SGD': r'S$',
  };

  /// Returns the display symbol for [currencyCode], defaulting to PHP (₱).
  static String symbolFor(String currencyCode) {
    final normalized = currencyCode.trim().toUpperCase();
    return currencySymbols[normalized] ?? currencySymbols['PHP']!;
  }

  /// Formats integer [centavos] without floating-point arithmetic.
  ///
  /// When [hideAmounts] is true, returns `'••••'` for privacy in public.
  static String formatCentavos(
    int centavos, {
    String currencyCode = 'PHP',
    bool hideAmounts = false,
    bool showSign = false,
  }) {
    if (hideAmounts) {
      return '••••';
    }

    final symbol = symbolFor(currencyCode);
    final isNegative = centavos < 0;
    final absCentavos = centavos.abs();
    final wholeUnits = absCentavos ~/ 100;
    final minorUnits = absCentavos % 100;

    final groupedWhole = _groupThousands(wholeUnits);
    final minorPadded = minorUnits.toString().padLeft(2, '0');

    final prefix = isNegative
        ? '-'
        : (showSign && centavos > 0 ? '+' : '');

    return '$prefix$symbol$groupedWhole.$minorPadded';
  }

  static String _groupThousands(int value) {
    final digits = value.toString();
    if (digits.length <= 3) {
      return digits;
    }

    final buffer = StringBuffer();
    final remainder = digits.length % 3;
    if (remainder != 0) {
      buffer.write(digits.substring(0, remainder));
      if (digits.length > remainder) {
        buffer.write(',');
      }
    }

    for (var i = remainder; i < digits.length; i += 3) {
      buffer.write(digits.substring(i, i + 3));
      if (i + 3 < digits.length) {
        buffer.write(',');
      }
    }
    return buffer.toString();
  }
}
