import '../../core/lifecycle/lifecycle_models.dart';
import '../../l10n/generated/app_localizations.dart';

String associationLabel(AppLocalizations l10n, AssociationStatus s) =>
    switch (s) {
      AssociationStatus.active => l10n.associationActive,
      AssociationStatus.inactive => l10n.associationInactive,
      AssociationStatus.temporarilyAway => l10n.associationTemporarilyAway,
      AssociationStatus.underReview => l10n.associationUnderReview,
    };

String noteTypeLabel(AppLocalizations l10n, NoteType t) => switch (t) {
  NoteType.general => l10n.noteTypeGeneral,
  NoteType.status => l10n.noteTypeStatus,
  NoteType.family => l10n.noteTypeFamily,
  NoteType.verification => l10n.noteTypeVerification,
};

String visibilityLabel(AppLocalizations l10n, NoteVisibility v) => switch (v) {
  NoteVisibility.adminOnly => l10n.noteVisibilityAdminOnly,
  NoteVisibility.adminAndEditor => l10n.noteVisibilityAdminAndEditor,
};
