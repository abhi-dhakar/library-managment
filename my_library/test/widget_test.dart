import 'package:flutter_test/flutter_test.dart';

import 'package:my_library/core/utils/validators.dart';

void main() {
  group('Validators', () {
    test('required rejects empty or whitespace', () {
      expect(Validators.required(null), isNotNull);
      expect(Validators.required(''), isNotNull);
      expect(Validators.required('   '), isNotNull);
      expect(Validators.required('abc'), isNull);
    });

    test('required accepts custom field name', () {
      expect(
        Validators.required('', field: 'Library name'),
        equals('Library name is required'),
      );
    });

    test('minLength enforces minimum length', () {
      expect(Validators.minLength('ab', 5), isNotNull);
      expect(Validators.minLength('abcde', 5), isNull);
    });

    test('mobile rejects invalid values', () {
      expect(Validators.mobile(null), isNotNull);
      expect(Validators.mobile(''), isNotNull);
      expect(
        Validators.mobile('123'),
        equals('Please enter a valid mobile number'),
      );
      expect(Validators.mobile('+91 98765 43210'), isNull);
    });

    test('optionalMobile accepts empty values', () {
      expect(Validators.optionalMobile(null), isNull);
      expect(Validators.optionalMobile(''), isNull);
      expect(Validators.optionalMobile('   '), isNull);
    });

    test('optionalMobile validates non-empty values', () {
      expect(
        Validators.optionalMobile('123'),
        equals('Please enter a valid mobile number'),
      );
      expect(Validators.optionalMobile('+91 98765 43210'), isNull);
    });
  });
}
