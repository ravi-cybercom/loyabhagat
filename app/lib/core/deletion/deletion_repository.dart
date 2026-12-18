import 'deletion_models.dart';

/// Account deletion requests (M16). The database checks every permission;
/// Admin decisions go through the admin-users server function, which also
/// removes the photo files and the sign-in account.
abstract interface class DeletionRepository {
  /// The signed-in user's open request, or null.
  Future<MyDeletionRequest?> myRequest();

  Future<void> request({String? reason});

  Future<void> withdraw();

  /// Waiting requests, or decided ones when [done] is true.
  Future<List<DeletionRequest>> list({bool done = false});

  Future<int> pendingCount();

  Future<void> review(
    String requestId,
    DeletionDecision decision, {
    String? note,
  });

  /// Erase a devotee record directly (a request by email or post).
  Future<void> eraseDevotee(String devoteeId, {required String reason});

  /// Retry removing the photo files and sign-in account of a request.
  Future<void> finish(String requestId);
}
