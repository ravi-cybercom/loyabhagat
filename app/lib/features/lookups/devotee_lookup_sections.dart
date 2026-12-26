import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/geo/geo_models.dart' show localName;
import '../../core/lookups/lookups_models.dart';
import '../../core/lookups/lookups_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../devotees/devotee_dialogs.dart';
import '../geography/geo_widgets.dart' show languageOf;
import 'lookup_dialogs.dart';
import 'lookup_labels.dart';
import 'sant_screens.dart' show SantAvatar;
import '../../shared/ui.dart';

Future<void> _run(
  BuildContext context,
  Future<void> Function() action,
  void Function() refresh,
  String done,
) async {
  try {
    await action();
    refresh();
    if (context.mounted) showMessage(context, done);
  } catch (e) {
    if (context.mounted) showMessage(context, '$e');
  }
}

String _range(BuildContext context, DateTime from, DateTime? to) {
  final l10n = AppLocalizations.of(context);
  final d = dateFormatOf(context);
  return to == null
      ? l10n.devoteeSince(d.format(from))
      : l10n.devoteeFromTo(d.format(from), d.format(to));
}

/// The devotee's category and its history (admin-only data). Shows nothing
/// when the server sends nothing: editors, devotees and anyone looking at
/// their own record.
class CategorySection extends ConsumerWidget {
  const CategorySection({required this.devoteeId, super.key});

  final String devoteeId;

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    CategoryInfo info,
  ) async {
    final l10n = AppLocalizations.of(context);
    final List<Category> categories;
    try {
      categories = await ref.read(categoriesProvider(false).future);
    } catch (e) {
      if (context.mounted) showMessage(context, '$e');
      return;
    }
    if (!context.mounted) return;
    final choice = await showDialog<CategoryChoice>(
      context: context,
      builder: (_) => CategoryChangeDialog(
        categories: categories,
        currentId: info.current?.categoryId,
      ),
    );
    if (choice == null || !context.mounted) return;
    await _run(
      context,
      () => ref
          .read(lookupsRepositoryProvider)
          .setDevoteeCategory(
            devoteeId,
            choice.categoryId,
            reason: choice.reason,
          ),
      () => ref
        ..invalidate(devoteeCategoryProvider(devoteeId))
        ..invalidate(categoriesProvider),
      l10n.saved,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final loaded = ref.watch(devoteeCategoryProvider(devoteeId));
    final info = loaded.value;
    if (info == null) {
      return SectionLoader(
        value: loaded,
        title: l10n.categoryTitle,
        onRetry: () => ref.invalidate(devoteeCategoryProvider(devoteeId)),
        builder: (_) => const SizedBox.shrink(),
      );
    }
    final current = info.current;
    final past = info.history.where((h) => !h.isOpen).toList();

    return SectionCard(
      key: const Key('category-section'),
      title: l10n.categoryTitle,
      children: [
        ActionTile(
          key: const Key('category-current'),
          leading: const Icon(Icons.label_outline),
          title: Text(
            current == null
                ? l10n.categoryNone
                : localName(current.name, current.nameGu, lang),
          ),
          subtitle: current == null
              ? null
              : Text(_range(context, current.validFrom, null)),
          action: info.canChange
              ? TextButton(
                  key: const Key('category-change'),
                  onPressed: () => _change(context, ref, info),
                  child: Text(l10n.categoryChange),
                )
              : null,
        ),
        if (past.isNotEmpty)
          ExpansionTile(
            key: const Key('category-history'),
            title: Text(l10n.categoryHistory(past.length)),
            children: [
              for (final h in past)
                ListTile(
                  title: Text(localName(h.name, h.nameGu, lang)),
                  subtitle: Text(
                    [
                      _range(context, h.validFrom, h.validTo),
                      if (h.endReason != null) h.endReason!,
                    ].join(', '),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// The devotee's Sants and seva, with add and end for users who may edit
/// the devotee. Ended links stay as history.
class SantSevaSection extends ConsumerWidget {
  const SantSevaSection({required this.devoteeId, super.key});

  final String devoteeId;

  void _refresh(WidgetRef ref) =>
      ref.invalidate(devoteeSantSevaProvider(devoteeId));

  Future<void> _addSant(
    BuildContext context,
    WidgetRef ref,
    SantSevaInfo info,
  ) async {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final List<Sant> sants;
    try {
      sants = await ref.read(santsProvider(false).future);
    } catch (e) {
      if (context.mounted) showMessage(context, '$e');
      return;
    }
    if (!context.mounted) return;
    final linked = {
      for (final s in info.sants)
        if (s.isOpen) s.santId,
    };
    final id = await showPickDialog(
      context,
      title: l10n.santPick,
      empty: l10n.santsEmpty,
      items: [
        for (final s in sants)
          if (!linked.contains(s.id))
            (
              id: s.id,
              label: santDisplayName(
                name: s.name,
                nameGu: s.nameGu,
                title: s.title,
                lang: lang,
              ),
            ),
      ],
    );
    if (id == null || !context.mounted) return;
    await _run(
      context,
      () => ref.read(lookupsRepositoryProvider).addDevoteeSant(devoteeId, id),
      () => _refresh(ref),
      l10n.saved,
    );
  }

  Future<void> _addSeva(
    BuildContext context,
    WidgetRef ref,
    SantSevaInfo info,
  ) async {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final List<SevaType> types;
    try {
      types = await ref.read(sevaTypesProvider(false).future);
    } catch (e) {
      if (context.mounted) showMessage(context, '$e');
      return;
    }
    if (!context.mounted) return;
    final linked = {
      for (final s in info.sevas)
        if (s.isOpen) s.sevaTypeId,
    };
    final id = await showPickDialog(
      context,
      title: l10n.sevaPick,
      empty: l10n.sevaTypesEmpty,
      items: [
        for (final t in types)
          if (!linked.contains(t.id))
            (id: t.id, label: localName(t.name, t.nameGu, lang)),
      ],
    );
    if (id == null || !context.mounted) return;
    final level = await showSevaLevelDialog(context, title: l10n.sevaLevel);
    if (level == null || !context.mounted) return;
    await _run(
      context,
      () => ref
          .read(lookupsRepositoryProvider)
          .addDevoteeSeva(devoteeId, id, level: level.level),
      () => _refresh(ref),
      l10n.saved,
    );
  }

  Future<void> _end(
    BuildContext context,
    WidgetRef ref, {
    required String name,
    required Future<void> Function(String reason) end,
  }) async {
    final l10n = AppLocalizations.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(
        title: l10n.linkEndTitle(name),
        message: l10n.linkEndMessage,
        action: l10n.linkEnd,
      ),
    );
    if (reason == null || !context.mounted) return;
    await _run(context, () => end(reason), () => _refresh(ref), l10n.saved);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SectionLoader(
      value: ref.watch(devoteeSantSevaProvider(devoteeId)),
      title: l10n.devoteeSantsTitle,
      onRetry: () => _refresh(ref),
      builder: (info) => _section(context, ref, info),
    );
  }

  Widget _section(BuildContext context, WidgetRef ref, SantSevaInfo info) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    if (info.isEmpty && !info.canEdit) return const SizedBox.shrink();
    final repo = ref.read(lookupsRepositoryProvider);
    final sants = info.sants.where((s) => s.isOpen).toList();
    final sevas = info.sevas.where((s) => s.isOpen).toList();
    final pastSants = info.sants.where((s) => !s.isOpen).toList();
    final pastSevas = info.sevas.where((s) => !s.isOpen).toList();

    return Column(
      key: const Key('sant-seva-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: l10n.devoteeSantsTitle,
          action: info.canEdit
              ? TextButton.icon(
                  key: const Key('devotee-sant-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.add),
                  onPressed: () => _addSant(context, ref, info),
                )
              : null,
          children: [
            if (sants.isEmpty) EmptyRow(l10n.santNone),
            for (final s in sants)
              ListTile(
                key: Key('devotee-sant-${s.linkId}'),
                leading: SantAvatar(photoPath: s.photo?.thumbPath),
                title: Text(
                  santDisplayName(
                    name: s.name,
                    nameGu: s.nameGu,
                    title: s.title,
                    lang: lang,
                  ),
                ),
                subtitle: Text(_range(context, s.validFrom, null)),
                trailing: info.canEdit
                    ? IconButton(
                        key: Key('devotee-sant-end-${s.linkId}'),
                        tooltip: l10n.linkEnd,
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () => _end(
                          context,
                          ref,
                          name: s.name,
                          end: (r) => repo.endDevoteeSant(s.linkId, reason: r),
                        ),
                      )
                    : null,
              ),
          ],
        ),
        SectionCard(
          title: l10n.devoteeSevaTitle,
          action: info.canEdit
              ? TextButton.icon(
                  key: const Key('devotee-seva-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.add),
                  onPressed: () => _addSeva(context, ref, info),
                )
              : null,
          children: [
            if (sevas.isEmpty) EmptyRow(l10n.sevaNone),
            for (final s in sevas)
              ListTile(
                key: Key('devotee-seva-${s.linkId}'),
                leading: const Icon(Icons.volunteer_activism_outlined),
                title: Text(localName(s.name, s.nameGu, lang)),
                subtitle: Text(
                  [
                    if (s.level != null) sevaLevelLabel(l10n, s.level),
                    _range(context, s.validFrom, null),
                  ].join(', '),
                ),
                onTap: info.canEdit
                    ? () async {
                        final picked = await showSevaLevelDialog(
                          context,
                          title: l10n.sevaLevel,
                          current: s.level,
                        );
                        if (picked == null ||
                            picked.level == s.level ||
                            !context.mounted) {
                          return;
                        }
                        await _run(
                          context,
                          () =>
                              repo.setDevoteeSevaLevel(s.linkId, picked.level),
                          () => _refresh(ref),
                          l10n.saved,
                        );
                      }
                    : null,
                trailing: info.canEdit
                    ? IconButton(
                        key: Key('devotee-seva-end-${s.linkId}'),
                        tooltip: l10n.linkEnd,
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () => _end(
                          context,
                          ref,
                          name: s.name,
                          end: (r) => repo.endDevoteeSeva(s.linkId, reason: r),
                        ),
                      )
                    : null,
              ),
          ],
        ),
        if (pastSants.isNotEmpty || pastSevas.isNotEmpty)
          SectionCard(
            children: [
              ExpansionTile(
                key: const Key('sant-seva-history'),
                title: Text(
                  l10n.santSevaHistory(pastSants.length + pastSevas.length),
                ),
                children: [
                  for (final s in pastSants)
                    ListTile(
                      leading: const Icon(Icons.self_improvement),
                      title: Text(
                        santDisplayName(
                          name: s.name,
                          nameGu: s.nameGu,
                          title: s.title,
                          lang: lang,
                        ),
                      ),
                      subtitle: Text(
                        [
                          _range(context, s.validFrom, s.validTo),
                          if (s.endReason != null) s.endReason!,
                        ].join(', '),
                      ),
                    ),
                  for (final s in pastSevas)
                    ListTile(
                      leading: const Icon(Icons.volunteer_activism_outlined),
                      title: Text(localName(s.name, s.nameGu, lang)),
                      subtitle: Text(
                        [
                          _range(context, s.validFrom, s.validTo),
                          if (s.endReason != null) s.endReason!,
                        ].join(', '),
                      ),
                    ),
                ],
              ),
            ],
          ),
      ],
    );
  }
}
