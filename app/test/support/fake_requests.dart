import 'dart:convert';

import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/requests/request_models.dart';
import 'package:loya_bhagat/core/requests/request_repository.dart';

/// In-memory RequestRepository. Tests set the data the screens read and
/// check [calls] for what was sent.
class FakeRequestRepository implements RequestRepository {
  FakeRequestRepository({
    SentRequest? registration,
    this.profile,
    this.family,
    List<SentRequest>? mine,
    List<RegistrationRow>? registrationRows,
    Map<String, RegistrationDetail>? registrationDetails,
    List<ChangeRequestRow>? changeRows,
    Map<String, ChangeRequestDetail>? changeDetails,
    this.counts = ReviewCounts.zero,
  }) : mine = mine ?? [],
       registrationRows = registrationRows ?? [],
       registrationDetails = registrationDetails ?? {},
       changeRows = changeRows ?? [],
       changeDetails = changeDetails ?? {},
       mineRegistration = registration;

  SentRequest? mineRegistration;
  MyProfile? profile;
  MyFamily? family;
  List<SentRequest> mine;
  List<RegistrationRow> registrationRows;
  Map<String, RegistrationDetail> registrationDetails;
  List<ChangeRequestRow> changeRows;
  Map<String, ChangeRequestDetail> changeDetails;
  ReviewCounts counts;
  final calls = <String>[];
  RegistrationInput? lastRegistration;
  Map<String, dynamic>? lastChange;
  AppException? failWith;

  final branches = const [
    BranchChoice(id: 'b-amd', code: 'AMD', name: 'Ahmedabad Branch'),
    BranchChoice(id: 'b-srt', code: 'SRT', name: 'Surat Branch'),
  ];

  Future<void> _record(String call) async {
    calls.add(call);
    if (failWith != null) throw failWith!;
  }

  @override
  Future<SentRequest?> myRegistration() async => mineRegistration;

  @override
  Future<List<BranchChoice>> registrationBranches() async => branches;

  @override
  Future<String> submitRegistration(RegistrationInput input) async {
    await _record('register:${input.geoUnitId}:${input.branchId}');
    lastRegistration = input;
    mineRegistration = SentRequest(
      id: mineRegistration?.id ?? 'reg-1',
      type: RequestType.registration,
      status: RequestStatus.pending,
      proposed: input.toJson(),
      submittedAt: DateTime(2026, 12, 18),
      geoUnitId: input.geoUnitId,
      branchId: input.branchId,
    );
    return mineRegistration!.id;
  }

  @override
  Future<void> withdrawRegistration() async {
    await _record('withdraw-registration');
    final r = mineRegistration!;
    mineRegistration = SentRequest(
      id: r.id,
      type: r.type,
      status: RequestStatus.withdrawn,
      proposed: r.proposed,
      submittedAt: r.submittedAt,
    );
  }

  @override
  Future<List<RegistrationRow>> registrations({
    RequestStatus status = RequestStatus.pending,
  }) async => registrationRows.where((r) => r.status == status).toList();

  @override
  Future<RegistrationDetail> registration(String id) async {
    final d = registrationDetails[id];
    if (d == null) throw const AppException('registration not found');
    return d;
  }

  @override
  Future<void> approveRegistration(String id, RegistrationApproval approval) =>
      _record('approve-registration:$id:${jsonEncode(approval.toJson())}');

  @override
  Future<void> returnRegistration(
    String id, {
    required String action,
    required String note,
  }) => _record('$action-registration:$id:$note');

  @override
  Future<ReviewCounts> reviewCounts() async => counts;

  @override
  Future<MyProfile> myProfile() async => profile!;

  @override
  Future<MyFamily> myFamily() async => family!;

  @override
  Future<List<SentRequest>> myRequests() async => mine;

  @override
  Future<String> submitChange(
    RequestType type,
    Map<String, dynamic> changes,
  ) async {
    await _record('submit:${type.code}:${jsonEncode(changes)}');
    lastChange = changes;
    return 'cr-new';
  }

  @override
  Future<void> resubmitChange(String id, Map<String, dynamic> changes) async {
    await _record('resubmit:$id:${jsonEncode(changes)}');
    lastChange = changes;
  }

  @override
  Future<void> withdrawChange(String id) async {
    await _record('withdraw:$id');
    mine = [
      for (final r in mine)
        if (r.id == id)
          SentRequest(
            id: r.id,
            type: r.type,
            status: RequestStatus.withdrawn,
            proposed: r.proposed,
            submittedAt: r.submittedAt,
          )
        else
          r,
    ];
  }

  @override
  Future<List<ChangeRequestRow>> changeRequests({
    RequestStatus status = RequestStatus.pending,
    RequestType? type,
  }) async => changeRows
      .where((r) => r.status == status && (type == null || r.type == type))
      .toList();

  @override
  Future<ChangeRequestDetail> changeRequest(String id) async {
    final d = changeDetails[id];
    if (d == null) throw const AppException('request not found');
    return d;
  }

  @override
  Future<void> approveChange(String id, {String? relativeId, String? note}) =>
      _record('approve-change:$id:$relativeId');

  @override
  Future<void> returnChange(
    String id, {
    required String action,
    required String note,
  }) => _record('$action-change:$id:$note');
}
