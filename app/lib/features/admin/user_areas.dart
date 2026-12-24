import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/geo/geo_models.dart';
import '../../core/geo/geo_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart';
import '../../shared/ui.dart';

/// "Areas" section of a user's page: the places and branches that limit
/// what an editor sees. Saved together with one Save button.
class UserAreasSection extends ConsumerWidget {
  const UserAreasSection({required this.userId, super.key});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scopes = ref.watch(userScopesProvider(userId));
    return switch (scopes) {
      AsyncValue(:final value?) => _AreasEditor(
        key: ValueKey(value),
        userId: userId,
        initial: value,
      ),
      AsyncValue(:final error?) => SectionCard(
        title: AppLocalizations.of(context).userAreas,
        children: [
          ErrorRow(
            '$error',
            onRetry: () => ref.invalidate(userScopesProvider(userId)),
          ),
        ],
      ),
      _ => const LinearProgressIndicator(),
    };
  }
}

class _AreasEditor extends ConsumerStatefulWidget {
  const _AreasEditor({required this.userId, required this.initial, super.key});

  final String userId;
  final List<UserScope> initial;

  @override
  ConsumerState<_AreasEditor> createState() => _AreasEditorState();
}

class _AreasEditorState extends ConsumerState<_AreasEditor> {
  late final List<UserScope> _scopes = [...widget.initial];
  bool _busy = false;

  bool get _changed =>
      _scopes.length != widget.initial.length ||
      !_scopes.toSet().containsAll(widget.initial);

  void _add(UserScope s) {
    if (!_scopes.contains(s)) setState(() => _scopes.add(s));
  }

  Future<void> _addPlace() async {
    final hit = await showGeoPicker(context);
    if (hit != null) {
      _add(
        UserScope(
          kind: ScopeKind.geo,
          id: hit.id,
          name: hit.name,
          fullName: hit.fullName,
        ),
      );
    }
  }

  Future<void> _addBranch() async {
    final branch = await showDialog<Branch>(
      context: context,
      builder: (_) => const _BranchPickerDialog(),
    );
    if (branch != null) {
      _add(
        UserScope(
          kind: ScopeKind.branch,
          id: branch.id,
          name: branch.name,
          fullName: '${branch.name} (${branch.code})',
        ),
      );
    }
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await ref
          .read(geoRepositoryProvider)
          .setUserScopes(
            widget.userId,
            geoUnitIds: [
              for (final s in _scopes)
                if (s.kind == ScopeKind.geo) s.id,
            ],
            branchIds: [
              for (final s in _scopes)
                if (s.kind == ScopeKind.branch) s.id,
            ],
          );
      ref.invalidate(userScopesProvider(widget.userId));
      if (mounted) showMessage(context, l10n.saved);
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AbsorbPointer(
      absorbing: _busy,
      child: SectionCard(
        title: l10n.userAreas,
        hint: l10n.userAreasHint,
        children: [
          if (_scopes.isEmpty)
            EmptyRow(l10n.userAreasNone, key: const Key('areas-none')),
          for (final s in _scopes)
            ListTile(
              key: Key('area-${s.id}'),
              leading: Icon(
                s.kind == ScopeKind.branch
                    ? Icons.account_tree_outlined
                    : Icons.place_outlined,
              ),
              title: Text(s.fullName),
              trailing: IconButton(
                tooltip: l10n.remove,
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _scopes.remove(s)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton.icon(
                  key: const Key('areas-add-place'),
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: Text(l10n.userAreasAddPlace),
                  onPressed: _addPlace,
                ),
                OutlinedButton.icon(
                  key: const Key('areas-add-branch'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.userAreasAddBranch),
                  onPressed: _addBranch,
                ),
                FilledButton(
                  key: const Key('areas-save'),
                  onPressed: _changed ? _save : null,
                  child: Text(l10n.save),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BranchPickerDialog extends ConsumerWidget {
  const _BranchPickerDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final branches = ref.watch(branchesProvider);
    return AlertDialog(
      title: Text(l10n.userAreasAddBranch),
      content: SizedBox(
        width: 400,
        height: 320,
        child: AsyncView(
          value: branches,
          onRetry: () => ref.invalidate(branchesProvider),
          builder: (all) {
            final open = all.where((b) => b.isActive).toList();
            if (open.isEmpty) {
              return EmptyState(
                icon: Icons.account_tree_outlined,
                text: l10n.branchesEmpty,
              );
            }
            return ListView(
              children: [
                for (final b in open)
                  ListTile(
                    key: Key('pick-branch-${b.id}'),
                    title: Text(localName(b.name, b.nameGu, lang)),
                    subtitle: Text(b.code),
                    onTap: () => Navigator.pop(context, b),
                  ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}
