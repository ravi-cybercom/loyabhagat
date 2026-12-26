import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/devotee/devotee_models.dart';
import '../../core/geo/geo_models.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/launch.dart';
import '../../shared/ui.dart';
import '../geography/geo_widgets.dart';
import '../photos/photo_widgets.dart';

/// Devotees as a table, for computer screens. The heading stays while the
/// rows scroll; columns that do not fit are left out, least needed first.
class DevoteeTable extends StatelessWidget {
  const DevoteeTable({
    required this.items,
    required this.thumbs,
    required this.onOpen,
    required this.footer,
    this.onEdit,
    super.key,
  });

  final List<DevoteeSummary> items;

  /// Photo paths by devotee.
  final Map<String, String> thumbs;
  final void Function(DevoteeSummary d) onOpen;
  final void Function(DevoteeSummary d)? onEdit;

  /// Below the last row.
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppColors.of(context);
    final lang = languageOf(context);
    final text = Theme.of(context).textTheme;
    final figures = text.bodyMedium!.copyWith(fontFeatures: AppType.figures);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
      child: LayoutBuilder(
        builder: (context, box) {
          final showPlace = box.maxWidth >= 900;
          final showStatus = box.maxWidth >= 780;

          Widget row(
            Widget name,
            Widget branch,
            Widget place,
            Widget phone,
            Widget age,
            Widget status,
            Widget actions,
          ) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
            child: Row(
              spacing: AppSpace.page,
              children: [
                Expanded(flex: 5, child: name),
                Expanded(flex: 3, child: branch),
                if (showPlace) Expanded(flex: 3, child: place),
                SizedBox(width: 132, child: phone),
                SizedBox(width: 40, child: age),
                if (showStatus) SizedBox(width: 132, child: status),
                SizedBox(width: 84, child: actions),
              ],
            ),
          );

          Widget cell(String? v, {TextStyle? style, TextAlign? align}) => Text(
            v ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: style ?? text.bodyMedium,
          );
          final head = text.labelMedium!.copyWith(color: c.muted);

          return Card(
            key: const Key('devotee-table'),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ColoredBox(
                  color: c.raised.withValues(alpha: 0.5),
                  child: SizedBox(
                    height: 44,
                    child: row(
                      cell(l10n.devoteeName, style: head),
                      cell(l10n.devoteeBranch, style: head),
                      cell(l10n.colPlace, style: head),
                      cell(l10n.colPhone, style: head),
                      cell(l10n.colAge, style: head, align: TextAlign.end),
                      cell(l10n.colStatus, style: head),
                      const SizedBox.shrink(),
                    ),
                  ),
                ),
                const Divider(),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: items.length + 1,
                    itemBuilder: (context, i) {
                      if (i == items.length) return footer;
                      final d = items[i];
                      final name = localName(d.fullName, d.fullNameGu, lang);
                      final phone = d.primaryMobile;
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          border: i == 0
                              ? null
                              : Border(top: BorderSide(color: c.hairline)),
                        ),
                        child: InkWell(
                          key: Key('devotee-${d.id}'),
                          onTap: () => onOpen(d),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 60),
                            child: row(
                              Row(
                                children: [
                                  PhotoAvatar(
                                    key: Key('devotee-avatar-${d.id}'),
                                    path: thumbs[d.id],
                                    name: name,
                                    deceased: d.isDeceased,
                                    radius: 18,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        cell(name, style: text.titleSmall),
                                        cell(
                                          d.code,
                                          style: text.labelSmall!.copyWith(
                                            color: c.muted,
                                            fontFeatures: AppType.figures,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              cell(
                                d.branchName == null
                                    ? null
                                    : localName(
                                        d.branchName!,
                                        d.branchNameGu,
                                        lang,
                                      ),
                              ),
                              cell(
                                d.place == null
                                    ? null
                                    : localName(d.place!, d.placeGu, lang),
                              ),
                              cell(
                                phone == null ? null : formatPhone(phone),
                                style: figures,
                              ),
                              cell(
                                d.age?.toString(),
                                style: figures,
                                align: TextAlign.end,
                              ),
                              _Status(d),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (phone != null && !d.isDeceased)
                                    IconButton(
                                      key: Key('devotee-call-${d.id}'),
                                      tooltip: l10n.devoteeCall,
                                      icon: const Icon(
                                        Icons.call_outlined,
                                        size: 20,
                                      ),
                                      onPressed: () =>
                                          callNumber(context, phone),
                                    ),
                                  if (onEdit != null && !d.isArchived)
                                    IconButton(
                                      key: Key('devotee-row-edit-${d.id}'),
                                      tooltip: l10n.edit,
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 20,
                                      ),
                                      onPressed: () => onEdit!(d),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The one thing about a devotee worth marking in a list. Most are living
/// and at home, which is said quietly.
class _Status extends StatelessWidget {
  const _Status(this.d);

  final DevoteeSummary d;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final Widget mark;
    if (d.isArchived) {
      mark = StatusPill(l10n.devoteeArchived, tone: PillTone.warning);
    } else if (d.isDeceased) {
      mark = StatusPill(
        key: Key('devotee-deceased-${d.id}'),
        l10n.devoteeDeceased,
      );
    } else if (d.livingAway) {
      mark = StatusPill(l10n.searchLivingAway);
    } else {
      mark = Text(
        l10n.statusLiving,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return Align(alignment: AlignmentDirectional.centerStart, child: mark);
  }
}
