import 'package:loya_bhagat/core/deletion/deletion_models.dart';
import 'package:loya_bhagat/core/deletion/deletion_repository.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';

DeletionRequest deletionRequest(
  String id, {
  String status = 'pending',
  String? outcome,
  String? devoteeId = 'd1',
  String? devoteeCode = 'LB-000001',
  String? devoteeName = 'Ravi Patel',
  String? displayName = 'Ravi',
  bool hasLogin = true,
  bool isMine = false,
  String? reason = 'Moving abroad',
  bool cleanupPending = false,
}) => DeletionRequest(
  id: id,
  source: 'self',
  status: status,
  outcome: outcome,
  requestedAt: DateTime(2026, 12, 18, 10),
  reviewedAt: status == 'pending' ? null : DateTime(2026, 12, 18, 12),
  reviewedBy: status == 'pending' ? null : 'Asha Admin',
  displayName: displayName,
  devoteeId: devoteeId,
  devoteeCode: devoteeCode,
  devoteeName: devoteeName,
  hasLogin: hasLogin,
  isMine: isMine,
  reason: status == 'pending' ? reason : null,
  cleanupPending: cleanupPending,
);

/// Keeps requests in memory and applies decisions the way the database does.
class FakeDeletionRepository implements DeletionRepository {
  FakeDeletionRepository({this.mine, List<DeletionRequest>? requests})
    : requests = requests ?? [];

  MyDeletionRequest? mine;
  final List<DeletionRequest> requests;
  final List<String> calls = [];
  String? lastReason;
  String? failWith;

  void _maybeFail() {
    final message = failWith;
    if (message != null) throw AppException(message);
  }

  @override
  Future<MyDeletionRequest?> myRequest() async => mine;

  @override
  Future<void> request({String? reason}) async {
    _maybeFail();
    calls.add('request');
    lastReason = reason;
    mine = MyDeletionRequest(id: 'mine', requestedAt: DateTime(2026, 12, 18));
  }

  @override
  Future<void> withdraw() async {
    _maybeFail();
    calls.add('withdraw');
    mine = null;
  }

  @override
  Future<List<DeletionRequest>> list({bool done = false}) async =>
      requests.where((r) => r.isPending != done).toList();

  @override
  Future<int> pendingCount() async => requests.where((r) => r.isPending).length;

  @override
  Future<void> review(
    String requestId,
    DeletionDecision decision, {
    String? note,
  }) async {
    _maybeFail();
    calls.add('review:$requestId:${decision.wire}:${note ?? ''}');
    final i = requests.indexWhere((r) => r.id == requestId);
    final r = requests[i];
    requests[i] = deletionRequest(
      r.id,
      status: decision == DeletionDecision.reject ? 'rejected' : 'completed',
      outcome: switch (decision) {
        DeletionDecision.erase => 'erased',
        DeletionDecision.accountOnly => 'account_only',
        DeletionDecision.reject => null,
      },
      devoteeId: r.devoteeId,
      devoteeCode: r.devoteeCode,
      devoteeName: decision == DeletionDecision.erase ? null : r.devoteeName,
    );
  }

  @override
  Future<void> eraseDevotee(String devoteeId, {required String reason}) async {
    _maybeFail();
    calls.add('erase:$devoteeId:$reason');
  }

  @override
  Future<void> finish(String requestId) async {
    _maybeFail();
    calls.add('finish:$requestId');
    final i = requests.indexWhere((r) => r.id == requestId);
    final r = requests[i];
    requests[i] = deletionRequest(
      r.id,
      status: r.status,
      outcome: r.outcome,
      devoteeId: r.devoteeId,
      devoteeCode: r.devoteeCode,
      devoteeName: r.devoteeName,
    );
  }
}
