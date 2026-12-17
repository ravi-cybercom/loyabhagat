import 'lifecycle_models.dart';

/// Life status, association status and admin notes. The database decides who
/// may see or change each part; this class only asks.
abstract interface class LifecycleRepository {
  Future<LifeStatusInfo> lifeStatus(String devoteeId);

  /// Marks the devotee deceased. Any login of theirs is switched off and
  /// blocked; nothing is deleted.
  Future<void> markDeceased(String devoteeId, DeathDraft death);

  /// Puts a devotee marked deceased by mistake back to alive.
  Future<void> restoreAlive(String devoteeId, {required String reason});

  Future<AdminSection> adminSection(String devoteeId);

  Future<void> setAssociationStatus(
    String devoteeId,
    AssociationStatus status, {
    required String reason,
    String? adminNotes,
  });

  Future<void> addNote(
    String devoteeId, {
    required NoteType type,
    required String note,
    required NoteVisibility visibility,
  });

  /// Takes a note off the profile; it stays in the records.
  Future<void> removeNote(String noteId, {required String reason});
}
