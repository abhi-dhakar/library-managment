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
}
