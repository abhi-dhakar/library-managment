import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:my_library/core/errors/failure.dart';

/// Maps an error thrown by the Supabase SDK onto the app's [Failure] hierarchy.
///
/// Database errors raised by the backend (`raise exception` inside the trusted
/// RPCs and constraint violations) arrive as [sb.PostgrestException]; their
/// message is already written for a human, so it is shown as-is.
Failure mapSupabaseError(Object error) {
  if (error is Failure) return error;
  if (error is SocketException || error is TimeoutException) {
    return NetworkFailure(error.toString());
  }
  if (error is sb.PostgrestException) return ServerFailure(error.message);
  if (error is sb.AuthException) return ServerFailure(error.message);
  return UnknownFailure(error.toString());
}
