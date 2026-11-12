import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/core/utils/validators.dart';

void main() {
  group('optionalWholeNumber', () {
    test('accepts an empty value', () {
      expect(Validators.optionalWholeNumber(null), isNull);
      expect(Validators.optionalWholeNumber('  '), isNull);
    });

    test('accepts zero and positive whole numbers', () {
      expect(Validators.optionalWholeNumber('0'), isNull);
      expect(Validators.optionalWholeNumber('40'), isNull);
    });

    test('rejects text, negatives and values above the maximum', () {
      expect(
        Validators.optionalWholeNumber('ten', field: 'Total seats'),
        'Total seats must be a whole number',
      );
      expect(
        Validators.optionalWholeNumber('-1', field: 'Total seats'),
        'Total seats cannot be negative',
      );
      expect(
        Validators.optionalWholeNumber('10', field: 'Digits', max: 6),
        'Digits cannot be more than 6',
      );
    });
  });

  group('seatCount', () {
    test('requires a count', () {
      expect(Validators.seatCount(''), 'Enter how many seats to create');
    });

    test('stays inside 1 - 500', () {
      expect(Validators.seatCount('0'), 'Create at least 1 seat');
      expect(Validators.seatCount('501'), 'Create at most 500 seats at a time');
      expect(Validators.seatCount('40'), isNull);
    });
  });

  group('optionalAmount', () {
    test('accepts an empty value and decimals', () {
      expect(Validators.optionalAmount(null), isNull);
      expect(Validators.optionalAmount('750.50'), isNull);
    });

    test('rejects text and negative amounts', () {
      expect(
        Validators.optionalAmount('free', field: 'Monthly fee'),
        'Monthly fee must be a number',
      );
      expect(
        Validators.optionalAmount('-5', field: 'Monthly fee'),
        'Monthly fee cannot be negative',
      );
    });
  });

  group('optionalDueDay', () {
    test('accepts 1 - 28 so the day exists in every month', () {
      expect(Validators.optionalDueDay(''), isNull);
      expect(Validators.optionalDueDay('1'), isNull);
      expect(Validators.optionalDueDay('28'), isNull);
      expect(Validators.optionalDueDay('0'), 'Enter a day between 1 and 28');
      expect(Validators.optionalDueDay('31'), 'Enter a day between 1 and 28');
    });
  });
}
