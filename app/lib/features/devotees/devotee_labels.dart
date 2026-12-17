import '../../core/devotee/devotee_models.dart';
import '../../l10n/generated/app_localizations.dart';

String? genderLabel(AppLocalizations l10n, String? gender) => switch (gender) {
  'male' => l10n.genderMale,
  'female' => l10n.genderFemale,
  _ => null,
};

String vehicleLabel(AppLocalizations l10n, VehicleType t) => switch (t) {
  VehicleType.car => l10n.vehicleCar,
  VehicleType.bike => l10n.vehicleBike,
  VehicleType.other => l10n.vehicleOther,
};

String contactTypeLabel(AppLocalizations l10n, ContactType t) => switch (t) {
  ContactType.mobile => l10n.contactMobile,
  ContactType.landline => l10n.contactLandline,
  ContactType.email => l10n.contactEmail,
};
