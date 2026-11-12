import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/library_profile/data/library_profile_datasource.dart';
import 'package:my_library/features/library_profile/domain/library_profile_model.dart';

/// Business rules for the library profile (Phase 2.1).
class LibraryProfileRepository {
  LibraryProfileRepository(this._datasource);

  final LibraryProfileDatasource _datasource;

  Future<LibraryProfile> fetch(String libraryId) async {
    if (libraryId.isEmpty) {
      throw const ServerFailure('No library selected.');
    }
    final row = await _datasource.fetch(libraryId);
    return LibraryProfile.fromMap(row);
  }

  /// Saves the profile and returns what the database stored.
  ///
  /// The operating hours are validated here as well as in the form, because a
  /// closed library must never end up with a closing time before its opening
  /// time even if a screen forgets the check.
  Future<LibraryProfile> save(LibraryProfile profile) async {
    final trimmedName = profile.name.trim();
    if (trimmedName.isEmpty) {
      throw const ValidationFailure('Library name is required.');
    }
    if (profile.hasOperatingHours &&
        profile.closingMinutes! <= profile.openingMinutes!) {
      throw const ValidationFailure(
        'Closing time must be later than the opening time.',
      );
    }
    final row = await _datasource.update(profile.id, profile.toUpdateMap());
    return LibraryProfile.fromMap(row);
  }
}
