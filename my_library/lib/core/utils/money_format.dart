/// Display formatting for money.
///
/// The database stores money as `numeric(12,2)`; Dart only needs it for
/// display, so this keeps the format in one place (and out of the widgets).
class MoneyFormat {
  MoneyFormat._();

  /// `'₹750.00'`, or `'Not set'` when no amount is configured.
  static String amount(double? value) {
    if (value == null) return 'Not set';
    return '₹${value.toStringAsFixed(2)}';
  }

  /// `'₹750.00 / month'`.
  static String monthly(double? value) {
    if (value == null) return 'Fee not set';
    return '${amount(value)} / month';
  }

  /// Parses a text field into an amount, or null when left blank.
  static double? parse(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed.replaceAll(',', ''));
  }
}
