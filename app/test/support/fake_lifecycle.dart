import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/lifecycle/lifecycle_models.dart';
import 'package:loya_bhagat/core/lifecycle/lifecycle_repository.dart';

import 'fake_devotees.dart';

/// In-memory LifecycleRepository. What the user may do is set with the
/// flags; it keeps the fake devotee list in step when life status changes.
class FakeLifecycleRepository implements LifecycleRepository {
  FakeLifecycleRepository({this.devotees});

  final FakeDevoteeRepository? devotees;
  final calls = <String>[];
  final deaths = <String, DeathInfo>{};
  final lifeHistory = <String, List<LifeStatusChange>>{};
  final association = <String, AssociationStatus>{};
  final associationHistory = <String, List<AssociationChange>>{};
  final notes = <String, List<AdminNote>>{};

  bool canMarkDeceased = false;
  bool canRestore = false;

  /// Null: the user may not see the association status.
  bool canSeeAssociation = false;
  bool canSetAssociation = false;
  bool canSeeNotes = false;
  bool canWriteNote = false;
  bool canWriteAdminOnly = false;
  AppException? failWith;
  int _next = 1;

  Future<void> _record(String call) async {
    calls.add(call);
    if (failWith != null) throw failWith!;
  }

  @override
  Future<LifeStatusInfo> lifeStatus(String devoteeId) async {
    await _record('life:$devoteeId');
    final dead = deaths.containsKey(devoteeId);
    return LifeStatusInfo(
      lifeStatus: dead ? 'deceased' : 'alive',
      death: deaths[devoteeId],
      history: lifeHistory[devoteeId] ?? const [],
      canMarkDeceased: canMarkDeceased && !dead,
      canRestore: canRestore && dead,
    );
  }

  @override
  Future<void> markDeceased(String devoteeId, DeathDraft death) async {
    await _record(
      'deceased:$devoteeId:${isoDate(death.dateOfDeath)}:'
      '${death.isApproximate}:${death.location}:${death.notes}',
    );
    deaths[devoteeId] = DeathInfo(
      dateOfDeath: death.dateOfDeath,
      isApproximate: death.isApproximate,
      location: death.location,
      notes: death.notes,
      recordedAt: DateTime(2026, 12, 17),
      recordedBy: 'Asha',
    );
    lifeHistory
        .putIfAbsent(devoteeId, () => [])
        .insert(
          0,
          LifeStatusChange(
            status: 'deceased',
            changedAt: DateTime(2026, 12, 17),
            dateOfDeath: death.dateOfDeath,
            isApproximate: death.isApproximate,
            changedBy: 'Asha',
          ),
        );
    devotees?.setLifeStatus(devoteeId, 'deceased');
  }

  @override
  Future<void> restoreAlive(String devoteeId, {required String reason}) async {
    await _record('restore:$devoteeId:$reason');
    deaths.remove(devoteeId);
    lifeHistory
        .putIfAbsent(devoteeId, () => [])
        .insert(
          0,
          LifeStatusChange(
            status: 'alive',
            changedAt: DateTime(2026, 12, 17),
            reason: reason,
            changedBy: 'Asha',
          ),
        );
    devotees?.setLifeStatus(devoteeId, 'alive');
  }

  @override
  Future<AdminSection> adminSection(String devoteeId) async {
    await _record('admin:$devoteeId');
    return AdminSection(
      association: canSeeAssociation
          ? AssociationInfo(
              status: association[devoteeId] ?? AssociationStatus.active,
              since: DateTime(2020),
              history: associationHistory[devoteeId] ?? const [],
            )
          : null,
      canSetAssociation: canSetAssociation,
      notes: canSeeNotes ? (notes[devoteeId] ?? const []) : null,
      canWriteNote: canWriteNote,
      canWriteAdminOnly: canWriteAdminOnly,
    );
  }

  @override
  Future<void> setAssociationStatus(
    String devoteeId,
    AssociationStatus status, {
    required String reason,
    String? adminNotes,
  }) async {
    await _record('association:$devoteeId:${status.code}:$reason:$adminNotes');
    final old = association[devoteeId] ?? AssociationStatus.active;
    association[devoteeId] = status;
    associationHistory
        .putIfAbsent(devoteeId, () => [])
        .insert(
          0,
          AssociationChange(
            previousStatus: old,
            newStatus: status,
            reason: reason,
            adminNotes: adminNotes,
            changedAt: DateTime(2026, 12, 17),
            changedBy: 'Asha',
          ),
        );
  }

  @override
  Future<void> addNote(
    String devoteeId, {
    required NoteType type,
    required String note,
    required NoteVisibility visibility,
  }) async {
    await _record('note:$devoteeId:${type.name}:${visibility.code}:$note');
    notes
        .putIfAbsent(devoteeId, () => [])
        .insert(
          0,
          AdminNote(
            id: 'n${_next++}',
            type: type,
            note: note,
            visibility: visibility,
            createdAt: DateTime(2026, 12, 17),
            createdBy: 'Asha',
            canRemove: true,
          ),
        );
  }

  @override
  Future<void> removeNote(String noteId, {required String reason}) async {
    await _record('remove-note:$noteId:$reason');
    for (final list in notes.values) {
      list.removeWhere((n) => n.id == noteId);
    }
  }
}
