import '../../core/lookups/lookups_models.dart';
import '../../l10n/generated/app_localizations.dart';

String sevaLevelLabel(AppLocalizations l10n, SevaLevel? level) =>
    switch (level) {
      SevaLevel.canHelp => l10n.sevaLevelCanHelp,
      SevaLevel.experienced => l10n.sevaLevelExperienced,
      null => l10n.sevaLevelNotSet,
    };
