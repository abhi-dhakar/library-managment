import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/features/auth/domain/auth_provider.dart';
import 'package:my_library/features/auth/domain/user_model.dart';

/// The signed-in owner's membership, once loaded.
///
/// Phase 2 features read the library from here instead of taking a
/// `library_id` from the UI: the value comes from the membership row Supabase
/// returned for `auth.uid()`, so a client cannot point a screen at somebody
/// else's library.
final currentMemberProvider = Provider<UserModel?>((ref) {
  return ref.watch(authProvider).user;
});

/// ID of the library the signed-in owner is an approved member of.
///
/// Empty until the membership is loaded; every Phase 2 provider reloads when
/// this changes (sign out, approval change, library switch).
final currentLibraryIdProvider = Provider<String>((ref) {
  return ref.watch(currentMemberProvider)?.libraryId ?? '';
});
