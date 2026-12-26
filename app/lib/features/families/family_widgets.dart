import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/devotee/devotee_models.dart';
import '../../core/family/family_models.dart';
import '../../l10n/generated/app_localizations.dart';
import '../devotees/devotee_dialogs.dart';
import '../geography/geo_widgets.dart' show languageOf;
import '../../shared/ui.dart';

/// One person in a family list. Opens their profile when they are in the
/// user's areas; someone outside shows name, branch and life status only.
class FamilyPersonTile extends StatelessWidget {
  const FamilyPersonTile({
    required this.person,
    this.relation,
    this.lines = const [],
    this.pills = const [],
    this.trailing,
    super.key,
  });

  final FamilyPerson person;

  /// How they are related, shown first under the name.
  final String? relation;
  final List<String> lines;

  /// Short facts shown as pills, before the person's own status.
  final List<Widget> pills;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final p = person;
    final branch = p.branch(lang);
    final first = [?relation, ?branch].join(', ');
    final hasSubtitle =
        first.isNotEmpty ||
        lines.isNotEmpty ||
        pills.isNotEmpty ||
        p.isDeceased ||
        !p.inScope;
    return ListTile(
      leading: PersonAvatar(name: p.name(lang), deceased: p.isDeceased),
      title: Text(p.name(lang)),
      subtitle: !hasSubtitle
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (first.isNotEmpty) Text(first),
                for (final line in lines) Text(line),
                PillRow([
                  ...pills,
                  if (p.isDeceased) StatusPill(l10n.devoteeDeceased),
                  if (!p.inScope) StatusPill(l10n.familyOutsideArea),
                ]),
              ],
            ),
      trailing:
          trailing ?? (p.inScope ? const Icon(Icons.chevron_right) : null),
      onTap: p.inScope ? () => context.push('/devotees/${p.id}') : null,
    );
  }
}

/// Picks a devotee, or null. Uses the devotee search.
Future<DevoteeSummary?> pickDevotee(
  BuildContext context, {
  required String title,
  String? excludeId,
}) => showDialog<DevoteeSummary>(
  context: context,
  builder: (_) => DevoteePickerDialog(title: title, excludeId: excludeId),
);
