/// Form-field validators used across registration and other forms.
///
/// Each validator returns an error message string when invalid, or `null`
/// when valid. They are pure functions, making them easy to unit test.
class Validators {
  Validators._();

  /// Requires a non-empty (non-whitespace) value.
  static String? required(String? value, {String field = 'This field'}) {
    if (value == null || value.trim().isEmpty) {
      return '$field is required';
    }
    return null;
  }

  /// Requires a value of at least [minLength] non-whitespace characters.
  static String? minLength(
    String? value,
    int minLength, {
    String field = 'This field',
  }) {
    if (value == null || value.trim().length < minLength) {
      return '$field must be at least $minLength characters';
    }
    return null;
  }

  /// Validates a mobile number: optional leading '+', digits only, reasonable
  /// length.
  static String? mobile(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Mobile number is required';
    }
    final digits = value.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.length < 7) {
      return 'Please enter a valid mobile number';
    }
    return null;
  }

  /// Validates an optional mobile number: empty is accepted, otherwise the
  /// value must pass [mobile].
  static String? optionalMobile(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return mobile(value);
  }

  /// Validates a whole number between 0 and [max]. Empty means "not set".
  static String? optionalWholeNumber(
    String? value, {
    String field = 'This field',
    int max = 1000000,
  }) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = int.tryParse(value.trim());
    if (parsed == null) return '$field must be a whole number';
    if (parsed < 0) return '$field cannot be negative';
    if (parsed > max) return '$field cannot be more than $max';
    return null;
  }

  /// Validates a number of seats to generate in one go (1 - [max]).
  static String? seatCount(String? value, {int max = 500}) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter how many seats to create';
    }
    final parsed = int.tryParse(value.trim());
    if (parsed == null) return 'Enter a whole number';
    if (parsed < 1) return 'Create at least 1 seat';
    if (parsed > max) return 'Create at most $max seats at a time';
    return null;
  }

  /// Validates a money amount (rupees and paise). Empty means "not set".
  static String? optionalAmount(String? value, {String field = 'Amount'}) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = double.tryParse(value.trim());
    if (parsed == null) return '$field must be a number';
    if (parsed < 0) return '$field cannot be negative';
    if (parsed > 10000000) return '$field looks too large';
    return null;
  }

  /// Validates a fee due day (1 - 28, so it exists in every month).
  static String? optionalDueDay(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = int.tryParse(value.trim());
    if (parsed == null) return 'Enter a day between 1 and 28';
    if (parsed < 1 || parsed > 28) return 'Enter a day between 1 and 28';
    return null;
  }
}
