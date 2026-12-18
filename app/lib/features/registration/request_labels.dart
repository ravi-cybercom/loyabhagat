import '../../core/requests/request_models.dart';
import '../../l10n/generated/app_localizations.dart';

String requestStatusLabel(AppLocalizations l10n, RequestStatus s) =>
    switch (s) {
      RequestStatus.pending => l10n.requestStatusPending,
      RequestStatus.needsCorrection => l10n.requestStatusCorrection,
      RequestStatus.approved => l10n.requestStatusApproved,
      RequestStatus.rejected => l10n.requestStatusRejected,
      RequestStatus.withdrawn => l10n.requestStatusWithdrawn,
    };

String requestTypeLabel(AppLocalizations l10n, RequestType t) => switch (t) {
  RequestType.registration => l10n.requestTypeRegistration,
  RequestType.profileUpdate => l10n.requestTypeProfile,
  RequestType.familyLink => l10n.requestTypeFamily,
};

String matchReasonLabel(AppLocalizations l10n, String reason) =>
    switch (reason) {
      'phone' => l10n.reviewMatchPhone,
      'name' => l10n.reviewMatchName,
      'date_of_birth' => l10n.reviewMatchDob,
      _ => reason,
    };

/// The label of a field a devotee can ask to change.
String requestFieldLabel(AppLocalizations l10n, String field) =>
    switch (field) {
      'first_name' => l10n.devoteeFirstName,
      'middle_name' => l10n.devoteeMiddleName,
      'surname' => l10n.devoteeSurname,
      'first_name_gu' => l10n.devoteeFirstNameGu,
      'middle_name_gu' => l10n.devoteeMiddleNameGu,
      'surname_gu' => l10n.devoteeSurnameGu,
      'father_name' => l10n.devoteeFather,
      'date_of_birth' => l10n.devoteeDob,
      'dob_is_approximate' => l10n.devoteeDobApproximate,
      'education' => l10n.devoteeEducation,
      'occupation' => l10n.devoteeOccupation,
      'blood_group' => l10n.devoteeBloodGroup,
      'contacts' => l10n.devoteeContacts,
      'languages' => l10n.devoteeLanguages,
      'home_address' => l10n.addressTypeResidential,
      _ => field,
    };

/// A requested or current value as one line of text.
String requestValueText(AppLocalizations l10n, Object? value, String lang) {
  if (value == null) return l10n.reviewEmpty;
  if (value is String) return value.isEmpty ? l10n.reviewEmpty : value;
  if (value is bool || value is num) return '$value';
  if (value is List) {
    if (value.isEmpty) return l10n.reviewEmpty;
    return value
        .map(
          (v) =>
              v is Map ? (v['value'] ?? v.values.join(' ')).toString() : '$v',
        )
        .join(', ');
  }
  if (value is Map) {
    final place = lang == 'gu'
        ? value['place_gu'] ?? value['place']
        : value['place'];
    return [
      value['full_address'],
      value['landmark'],
      place,
      value['postal_code'],
    ].whereType<String>().where((s) => s.isNotEmpty).join(', ');
  }
  return '$value';
}
