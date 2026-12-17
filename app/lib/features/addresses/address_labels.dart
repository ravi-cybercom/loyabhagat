import '../../core/address/address_models.dart';
import '../../l10n/generated/app_localizations.dart';

String addressTypeLabel(AppLocalizations l10n, AddressType t) => switch (t) {
  AddressType.currentResidential => l10n.addressTypeResidential,
  AddressType.permanent => l10n.addressTypePermanent,
  AddressType.temporary => l10n.addressTypeTemporary,
  AddressType.business => l10n.addressTypeBusiness,
};

String ownershipLabel(AppLocalizations l10n, HouseOwnership o) => switch (o) {
  HouseOwnership.owned => l10n.ownershipOwned,
  HouseOwnership.rented => l10n.ownershipRented,
  HouseOwnership.familyOwned => l10n.ownershipFamily,
  HouseOwnership.other => l10n.ownershipOther,
  HouseOwnership.unknown => l10n.ownershipUnknown,
};

String stayReasonLabel(AppLocalizations l10n, StayReason r) => switch (r) {
  StayReason.employment => l10n.stayEmployment,
  StayReason.education => l10n.stayEducation,
  StayReason.business => l10n.stayBusiness,
  StayReason.marriage => l10n.stayMarriage,
  StayReason.medical => l10n.stayMedical,
  StayReason.other => l10n.stayOther,
};

String verificationLabel(AppLocalizations l10n, VerificationStatus v) =>
    switch (v) {
      VerificationStatus.verified => l10n.addressVerified,
      VerificationStatus.unverified => l10n.addressUnverified,
      VerificationStatus.needsCorrection => l10n.addressNeedsCorrection,
    };
