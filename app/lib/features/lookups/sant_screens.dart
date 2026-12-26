import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../core/geo/geo_providers.dart';
import '../../core/lookups/lookups_models.dart';
import '../../core/lookups/lookups_providers.dart';
import '../../core/photo/photo_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart' show languageOf;
import '../geography/geography_screen.dart' show runAndReport;
import 'lookup_dialogs.dart';
import '../../shared/ui.dart';
import '../../shared/layout.dart';

/// A round Sant photo, or a plain icon while it loads or when there is none.
class SantAvatar extends ConsumerWidget {
  const SantAvatar({required this.photoPath, this.radius = 20, super.key});

  final String? photoPath;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = photoPath;
    final bytes = p == null ? null : ref.watch(santPhotoBytesProvider(p)).value;
    return CircleAvatar(
      backgroundColor: AppColors.of(context).accentContainer,
      foregroundColor: AppColors.of(context).onAccentContainer,
      radius: radius,
      foregroundImage: bytes == null ? null : MemoryImage(bytes),
      child: Icon(Icons.self_improvement, size: radius),
    );
  }
}

/// Sadhu and Sant list (ADM-03).
class SantsScreen extends ConsumerWidget {
  const SantsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final sants = ref.watch(santsProvider(true));
    return PageScaffold(
      title: l10n.santsTitle,
      action: PageAction(
        key: const Key('sant-add'),
        icon: Icons.add,
        label: l10n.santAdd,
        onPressed: () async {
          final form = await showDialog<SantForm>(
            context: context,
            builder: (_) => SantDialog(heading: l10n.santAdd),
          );
          if (form == null || !context.mounted) return;
          String? id;
          await runAndReport(context, () async {
            id = await ref
                .read(lookupsRepositoryProvider)
                .createSant(
                  title: form.title,
                  name: form.name,
                  nameGu: form.nameGu,
                  notes: form.notes,
                );
            ref.invalidate(santsProvider);
          }, l10n.saved);
          if (id != null && context.mounted) context.go('/menu/sants/$id');
        },
      ),
      body: AsyncView(
        value: sants,
        onRetry: () => ref.invalidate(santsProvider(true)),
        builder: (all) => all.isEmpty
            ? EmptyState(icon: Icons.self_improvement, text: l10n.santsEmpty)
            : TileList(
                children: [
                  for (final s in all)
                    ListTile(
                      key: Key('sant-${s.id}'),
                      leading: SantAvatar(photoPath: s.photo?.thumbPath),
                      title: Text(
                        santDisplayName(
                          name: s.name,
                          nameGu: s.nameGu,
                          title: s.title,
                          lang: lang,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.branches.isEmpty
                                ? l10n.santNoBranches
                                : s.branches
                                      .map(
                                        (b) =>
                                            localName(b.name, b.nameGu, lang),
                                      )
                                      .join(', '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          PillRow([
                            if (!s.isActive) StatusPill(l10n.lookupSwitchedOff),
                          ]),
                        ],
                      ),
                      onTap: () => context.go('/menu/sants/${s.id}'),
                    ),
                ],
              ),
      ),
    );
  }
}

/// One Sant: details, photo, active switch, branches now and before.
class SantDetailScreen extends ConsumerWidget {
  const SantDetailScreen({required this.santId, super.key});

  final String santId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sants = ref.watch(santsProvider(true));
    return PageScaffold(
      title: l10n.santsTitle,
      body: AsyncView(
        value: sants,
        onRetry: () => ref.invalidate(santsProvider(true)),
        builder: (all) {
          final s = all.where((x) => x.id == santId).firstOrNull;
          if (s == null) {
            return EmptyState(
              icon: Icons.self_improvement,
              text: l10n.santsEmpty,
            );
          }
          return _SantBody(sant: s);
        },
      ),
    );
  }
}

class _SantBody extends ConsumerStatefulWidget {
  const _SantBody({required this.sant});

  final Sant sant;

  @override
  ConsumerState<_SantBody> createState() => _SantBodyState();
}

class _SantBodyState extends ConsumerState<_SantBody> {
  bool _busy = false;

  Sant get sant => widget.sant;

  void _refresh() => ref
    ..invalidate(santsProvider)
    ..invalidate(santBranchHistoryProvider(sant.id));

  Future<void> _photo(String choice) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(lookupsRepositoryProvider);
    if (choice == 'remove') {
      await runAndReport(context, () async {
        await repo.removeSantPhoto(sant.id);
        _refresh();
      }, l10n.photoRemoved);
      return;
    }
    final picked = await ref
        .read(photoPickerProvider)
        .pick(
          choice == 'camera' ? PhotoSourceKind.camera : PhotoSourceKind.gallery,
        );
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    await runAndReport(context, () async {
      final prepared = await ref.read(photoPreparerProvider)(picked);
      await repo.uploadSantPhoto(sant.id, prepared);
      _refresh();
    }, l10n.photoSaved);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _edit() async {
    final l10n = AppLocalizations.of(context);
    final form = await showDialog<SantForm>(
      context: context,
      builder: (_) => SantDialog(heading: l10n.edit, initial: sant),
    );
    if (form == null || !mounted) return;
    await runAndReport(context, () async {
      await ref
          .read(lookupsRepositoryProvider)
          .updateSant(
            sant.id,
            title: form.title,
            name: form.name,
            nameGu: form.nameGu,
            notes: form.notes,
            isActive: sant.isActive,
          );
      _refresh();
    }, l10n.saved);
  }

  Future<void> _addBranch() async {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final branches = await ref.read(branchesProvider.future);
    if (!mounted) return;
    final linked = {for (final b in sant.branches) b.branchId};
    final id = await showPickDialog(
      context,
      title: l10n.santAddBranch,
      empty: l10n.branchesEmpty,
      items: [
        for (final b in branches)
          if (b.isActive && !linked.contains(b.id))
            (id: b.id, label: localName(b.name, b.nameGu, lang)),
      ],
    );
    if (id == null || !mounted) return;
    await runAndReport(context, () async {
      await ref.read(lookupsRepositoryProvider).addSantBranch(sant.id, id);
      _refresh();
    }, l10n.saved);
  }

  Future<void> _endBranch(SantBranch b) async {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.santEndBranchTitle(localName(b.name, b.nameGu, lang))),
        content: Text(l10n.santEndBranchBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('sant-branch-end-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.santEndBranch),
          ),
        ],
      ),
    );
    if (!(ok ?? false) || !mounted) return;
    await runAndReport(context, () async {
      await ref.read(lookupsRepositoryProvider).endSantBranch(b.id);
      _refresh();
    }, l10n.saved);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final dates = dateFormatOf(context);
    final history = ref.watch(santBranchHistoryProvider(sant.id));

    return SectionColumns(
      aside: const {0, 2},
      header: Column(
        children: [
          const SizedBox(height: 8),
          Center(
            child: PopupMenuButton<String>(
              key: const Key('sant-photo-menu'),
              enabled: !_busy,
              tooltip: l10n.photoChange,
              onSelected: _photo,
              itemBuilder: (_) => [
                PopupMenuItem(
                  key: const Key('sant-photo-camera'),
                  value: 'camera',
                  child: ListTile(
                    leading: const Icon(Icons.photo_camera_outlined),
                    title: Text(l10n.photoTake),
                  ),
                ),
                PopupMenuItem(
                  key: const Key('sant-photo-gallery'),
                  value: 'gallery',
                  child: ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: Text(l10n.photoChoose),
                  ),
                ),
                if (sant.photo != null)
                  PopupMenuItem(
                    key: const Key('sant-photo-remove'),
                    value: 'remove',
                    child: ListTile(
                      leading: const Icon(Icons.hide_image_outlined),
                      title: Text(l10n.photoRemove),
                    ),
                  ),
              ],
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SantAvatar(
                    key: Key(
                      sant.photo == null
                          ? 'sant-photo-none'
                          : 'sant-photo-${sant.photo!.path}',
                    ),
                    photoPath: sant.photo?.path,
                    radius: 48,
                  ),
                  if (_busy) const CircularProgressIndicator(),
                ],
              ),
            ),
          ),
          ListTile(
            title: Text(
              santDisplayName(
                name: sant.name,
                nameGu: sant.nameGu,
                title: sant.title,
                lang: lang,
              ),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            subtitle: sant.notes == null ? null : Text(sant.notes!),
            trailing: IconButton(
              key: const Key('sant-edit'),
              tooltip: l10n.edit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: _edit,
            ),
          ),
        ],
      ),
      children: [
        SectionCard(
          children: [
            SwitchListTile(
              key: const Key('sant-active'),
              title: Text(l10n.lookupActive),
              subtitle: Text(l10n.santActiveHint),
              value: sant.isActive,
              onChanged: (v) => runAndReport(context, () async {
                await ref
                    .read(lookupsRepositoryProvider)
                    .updateSant(
                      sant.id,
                      title: sant.title,
                      name: sant.name,
                      nameGu: sant.nameGu,
                      notes: sant.notes,
                      isActive: v,
                    );
                _refresh();
              }, l10n.saved),
            ),
          ],
        ),
        SectionCard(
          title: l10n.santBranches,
          action: TextButton.icon(
            key: const Key('sant-branch-add'),
            icon: const Icon(Icons.add),
            label: Text(l10n.santAddBranch),
            onPressed: _addBranch,
          ),
          children: [
            if (sant.branches.isEmpty) EmptyRow(l10n.santNoBranches),
            for (final b in sant.branches)
              ListTile(
                key: Key('sant-branch-${b.id}'),
                leading: const Icon(Icons.account_tree_outlined),
                title: Text(localName(b.name, b.nameGu, lang)),
                subtitle: Text(l10n.branchSince(dates.format(b.validFrom))),
                trailing: IconButton(
                  key: Key('sant-branch-end-${b.id}'),
                  tooltip: l10n.santEndBranch,
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => _endBranch(b),
                ),
              ),
          ],
        ),
        ...switch (history) {
          AsyncValue(:final value?) when value.any((b) => !b.isOpen) => [
            SectionCard(
              title: l10n.branchHistory,
              children: [
                for (final b in value.where((b) => !b.isOpen))
                  ListTile(
                    key: Key('sant-branch-past-${b.id}'),
                    leading: const Icon(Icons.history),
                    title: Text(b.name),
                    subtitle: Text(
                      l10n.branchRange(
                        dates.format(b.validFrom),
                        dates.format(b.validTo!),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          _ => const <Widget>[],
        },
      ],
    );
  }
}
