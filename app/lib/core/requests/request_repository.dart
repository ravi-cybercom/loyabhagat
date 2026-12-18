import 'request_models.dart';

/// Self-registration, change requests and the devotee's own views. The
/// database decides who may see or approve each; this class only asks.
abstract interface class RequestRepository {
  // Applicant (signed in, no devotee record yet).
  Future<SentRequest?> myRegistration();
  Future<List<BranchChoice>> registrationBranches();
  Future<String> submitRegistration(RegistrationInput input);
  Future<void> withdrawRegistration();

  // Reviewers.
  Future<List<RegistrationRow>> registrations({
    RequestStatus status = RequestStatus.pending,
  });
  Future<RegistrationDetail> registration(String id);
  Future<void> approveRegistration(String id, RegistrationApproval approval);

  /// [action] is 'correct' or 'reject'; both need a note for the applicant.
  Future<void> returnRegistration(
    String id, {
    required String action,
    required String note,
  });
  Future<ReviewCounts> reviewCounts();

  // Devotee.
  Future<MyProfile> myProfile();
  Future<MyFamily> myFamily();
  Future<List<SentRequest>> myRequests();

  /// [type] is profile_update or family_link.
  Future<String> submitChange(RequestType type, Map<String, dynamic> changes);
  Future<void> resubmitChange(String id, Map<String, dynamic> changes);
  Future<void> withdrawChange(String id);

  // Reviewers of changes.
  Future<List<ChangeRequestRow>> changeRequests({
    RequestStatus status = RequestStatus.pending,
    RequestType? type,
  });
  Future<ChangeRequestDetail> changeRequest(String id);

  /// [relativeId] is required to approve a family link.
  Future<void> approveChange(String id, {String? relativeId, String? note});
  Future<void> returnChange(
    String id, {
    required String action,
    required String note,
  });
}
