/// Union of failure types returned by repositories and datasources.
///
/// Presenting failures as a sealed hierarchy lets the UI handle each kind
/// consistently (inline validation message, snackbar, error page) without
/// knowing implementation details.
sealed class Failure {
  const Failure([this.message]);

  final String? message;

  /// A user-facing message, falling back to a sensible default.
  String get userMessage {
    switch (this) {
      case ServerFailure():
        return message ?? 'A server error occurred. Please try again.';
      case NetworkFailure():
        return message ?? 'No internet connection. Please check your network.';
      case ValidationFailure():
        return message ?? 'Please check your input and try again.';
      case UnknownFailure():
        return message ?? 'Something unexpected happened. Please try again.';
    }
  }
}

/// The operation could not be completed because of a server response.
class ServerFailure extends Failure {
  const ServerFailure([String? message]) : super(message);
}

/// The operation could not be completed because of a network problem.
class NetworkFailure extends Failure {
  const NetworkFailure([String? message]) : super(message);
}

/// The operation could not be completed because input failed validation.
class ValidationFailure extends Failure {
  const ValidationFailure([String? message]) : super(message);
}

/// An unexpected or unmapped failure.
class UnknownFailure extends Failure {
  const UnknownFailure([String? message]) : super(message);
}
