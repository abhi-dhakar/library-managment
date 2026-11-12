import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/core/utils/money_format.dart';

void main() {
  group('MoneyFormat.amount', () {
    test('always shows two decimals', () {
      expect(MoneyFormat.amount(750), '₹750.00');
      expect(MoneyFormat.amount(750.5), '₹750.50');
      expect(MoneyFormat.amount(0), '₹0.00');
    });

    test('an unset fee is labelled, never shown as a bare zero', () {
      expect(MoneyFormat.amount(null), 'Not set');
    });
  });

  group('MoneyFormat.monthly', () {
    test('reads as a monthly amount', () {
      expect(MoneyFormat.monthly(800), '₹800.00 / month');
    });

    test('says when no fee is configured', () {
      expect(MoneyFormat.monthly(null), 'Fee not set');
    });
  });

  group('MoneyFormat.parse', () {
    test('blank means "not set", not zero', () {
      expect(MoneyFormat.parse(''), isNull);
      expect(MoneyFormat.parse('   '), isNull);
      expect(MoneyFormat.parse(null), isNull);
    });

    test('accepts thousands separators', () {
      expect(MoneyFormat.parse('1,250.50'), 1250.50);
    });

    test('rejects nonsense', () {
      expect(MoneyFormat.parse('abc'), isNull);
    });
  });
}
