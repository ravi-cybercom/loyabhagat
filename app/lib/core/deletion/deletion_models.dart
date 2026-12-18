/// Account deletion requests and legal erasure (DEV-14, M16).
library;

/// What an Admin decides for a request.
enum DeletionDecision {
  /// Erase the devotee record's personal details and remove the sign-in.
  erase('erase'),

  /// Remove the sign-in and keep the devotee record. Needs a reason.
  accountOnly('account_only'),

  /// Keep both. Needs a reason.
  reject('reject');

  const DeletionDecision(this.wire);

  final String wire;

  bool get needsReason => this != erase;
}

/// The signed-in user's own open request.
class MyDeletionRequest {
  const MyDeletionRequest({required this.id, required this.requestedAt});

  factory MyDeletionRequest.fromJson(Map<String, dynamic> json) =>
      MyDeletionRequest(
        id: json['id'] as String,
        requestedAt: DateTime.parse(json['requested_at'] as String).toLocal(),
      );

  final String id;
  final DateTime requestedAt;
}

/// A request in the Admin's queue.
class DeletionRequest {
  const DeletionRequest({
    required this.id,
    required this.source,
    required this.status,
    required this.requestedAt,
    this.outcome,
    this.reviewedAt,
    this.reviewedBy,
    this.displayName,
    this.devoteeId,
    this.devoteeCode,
    this.devoteeName,
    this.hasLogin = false,
    this.isMine = false,
    this.reason,
    this.reviewNote,
    this.cleanupPending = false,
  });

  factory DeletionRequest.fromJson(Map<String, dynamic> json) {
    DateTime? time(String key) => json[key] == null
        ? null
        : DateTime.parse(json[key] as String).toLocal();
    return DeletionRequest(
      id: json['id'] as String,
      source: json['source'] as String,
      status: json['status'] as String,
      outcome: json['outcome'] as String?,
      requestedAt: time('requested_at')!,
      reviewedAt: time('reviewed_at'),
      reviewedBy: json['reviewed_by'] as String?,
      displayName: json['display_name'] as String?,
      devoteeId: json['devotee_id'] as String?,
      devoteeCode: json['devotee_code'] as String?,
      devoteeName: json['devotee_name'] as String?,
      hasLogin: json['has_login'] as bool? ?? false,
      isMine: json['is_mine'] as bool? ?? false,
      reason: json['reason'] as String?,
      reviewNote: json['review_note'] as String?,
      cleanupPending: json['cleanup_pending'] as bool? ?? false,
    );
  }

  final String id;

  /// `self` (asked in the app) or `admin` (erased from a profile).
  final String source;

  /// `pending`, `withdrawn`, `rejected` or `completed`.
  final String status;

  /// `erased` or `account_only` when completed.
  final String? outcome;
  final DateTime requestedAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;

  /// The sign-in account's name, while the account exists.
  final String? displayName;
  final String? devoteeId;
  final String? devoteeCode;

  /// Null once the record is erased.
  final String? devoteeName;
  final bool hasLogin;

  /// The signed-in Admin's own request, which another Admin must decide.
  final bool isMine;
  final String? reason;
  final String? reviewNote;

  /// The photo files or sign-in account still have to be removed.
  final bool cleanupPending;

  bool get isPending => status == 'pending';

  /// The best name to show: the record's, then the account's.
  String? get name => devoteeName ?? displayName;
}
