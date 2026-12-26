import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/family/family_providers.dart';
import '../../core/family/family_tree.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../../shared/layout.dart';
import '../../shared/ui.dart';
import '../geography/geo_widgets.dart' show languageOf;
import 'devotee_family_section.dart' show AddRelativeDialog;
import 'family_tree_view.dart';
import 'family_widgets.dart';

String _missingLabel(AppLocalizations l10n, MissingDetail m) => switch (m) {
  MissingDetail.dateOfBirth => l10n.treeMissingDob,
  MissingDetail.mobile => l10n.treeMissingMobile,
  MissingDetail.address => l10n.treeMissingAddress,
  MissingDetail.father => l10n.treeMissingFather,
  MissingDetail.mother => l10n.treeMissingMother,
};

/// The Family tree tab (FAM-08). Staff choose any devotee in their areas; a
/// devotee sees their own family.
class FamilyTreeScreen extends ConsumerWidget {
  const FamilyTreeScreen({this.devoteeId, super.key});

  /// From the address, so a refresh or a saved link shows the same tree.
  final String? devoteeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final permissions = ref.watch(permissionsProvider);
    final staff = permissions.has(Permission.familyRead);
    final id = staff ? devoteeId ?? ref.watch(lastTreeProvider) : null;

    Future<void> choose() async {
      final picked = await pickDevotee(context, title: l10n.treeChoose);
      if (picked != null && context.mounted) {
        context.go('/family-tree?of=${picked.id}');
      }
    }

    if (staff && id == null) {
      final own = ref.watch(profileProvider).value?.devoteeId;
      return PageScaffold(
        title: l10n.navFamilyTree,
        body: EmptyState(
          icon: Icons.account_tree_outlined,
          text: l10n.treeEmpty,
          action: Column(
            spacing: AppSpace.sm,
            children: [
              FilledButton.icon(
                key: const Key('tree-choose'),
                onPressed: choose,
                icon: const Icon(Icons.person_search_outlined),
                label: Text(l10n.treeChoose),
              ),
              if (own != null)
                TextButton(
                  key: const Key('tree-mine'),
                  onPressed: () => context.go('/family-tree?of=$own'),
                  child: Text(l10n.treeMine),
                ),
            ],
          ),
        ),
      );
    }

    return PageScaffold(
      title: l10n.navFamilyTree,
      flush: true,
      actions: [
        if (staff)
          isWide(context)
              ? OutlinedButton.icon(
                  key: const Key('tree-choose'),
                  onPressed: choose,
                  icon: const Icon(Icons.person_search_outlined, size: 20),
                  label: Text(l10n.treeChange),
                )
              : IconButton(
                  key: const Key('tree-choose'),
                  tooltip: l10n.treeChange,
                  onPressed: choose,
                  icon: const Icon(Icons.person_search_outlined),
                ),
      ],
      body: AsyncView(
        value: ref.watch(familyTreeProvider(id)),
        onRetry: () => ref.invalidate(familyTreeProvider(id)),
        builder: (tree) => _Tree(tree: tree, staff: staff),
      ),
    );
  }
}

class _Tree extends ConsumerStatefulWidget {
  const _Tree({required this.tree, required this.staff});

  final FamilyTree tree;
  final bool staff;

  @override
  ConsumerState<_Tree> createState() => _TreeState();
}

class _TreeState extends ConsumerState<_Tree> {
  FamilyTree get tree => widget.tree;

  @override
  void initState() {
    super.initState();
    _remember();
  }

  @override
  void didUpdateWidget(_Tree old) {
    super.didUpdateWidget(old);
    if (old.tree.rootId != tree.rootId) _remember();
  }

  /// Only a tree that opened is remembered, never one that failed.
  void _remember() {
    if (!widget.staff) return;
    final id = tree.rootId;
    Future.microtask(() {
      if (mounted) ref.read(lastTreeProvider.notifier).show(id);
    });
  }

  /// Opens a page about someone in the tree and shows what changed there.
  Future<void> _open(String path) async {
    await context.push<Object?>(path);
    if (mounted) ref.invalidate(familyTreeProvider);
  }

  Future<void> _person(TreePerson p) async {
    final action = await showSheet<VoidCallback>(
      context,
      builder: (_) => _PersonSheet(
        tree: tree,
        person: p,
        staff: widget.staff,
        onOpen: () => _open('/devotees/${p.id}'),
        onEdit: () => _open('/devotees/${p.id}/edit'),
        onShowFrom: () => context.go('/family-tree?of=${p.id}'),
        onAddParent: (code) => _addParent(p, code),
        onAsk: () => context.go('/home/request-change'),
      ),
    );
    if (mounted) action?.call();
  }

  /// Adds the father or mother of [p]: someone recorded, or a new devotee.
  Future<void> _addParent(TreePerson p, String code) async {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    if (!widget.staff) {
      // Relatives are asked for on My family, where the office checks them.
      context.go('/my-family');
      return;
    }
    final canCreate = ref
        .read(permissionsProvider)
        .has(Permission.devoteeCreate);
    final choice = await showSheet<String>(
      context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                l10n.treeAddTitle(
                  tree.relation(code)?.label(lang) ?? '',
                  p.person.name(lang),
                ),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            ListTile(
              key: const Key('tree-add-recorded'),
              leading: const Icon(Icons.person_search_outlined),
              title: Text(l10n.treeAddRecorded),
              onTap: () => Navigator.pop(context, 'recorded'),
            ),
            if (canCreate)
              ListTile(
                key: const Key('tree-add-new'),
                leading: const Icon(Icons.person_add_alt),
                title: Text(l10n.treeAddNew),
                onTap: () => Navigator.pop(context, 'new'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'new') {
      await _open('/devotees/new?of=${p.id}&as=$code');
      return;
    }
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => AddRelativeDialog(devoteeId: p.id, typeCode: code),
    );
    if (done == true && mounted) {
      ref
        ..invalidate(familyTreeProvider)
        ..invalidate(devoteeFamilyProvider);
      showMessage(context, l10n.relativeAdded);
    }
  }

  Future<void> _missing() async {
    final picked = await showSheet<TreePerson>(
      context,
      builder: (_) => _MissingSheet(tree: tree),
    );
    if (picked != null && mounted) await _person(picked);
  }

  bool get _mayAddParent => widget.staff
      ? tree.canManage
      : ref.watch(permissionsProvider).has(Permission.selfRequestChange);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final incomplete = tree.incomplete.length;
    final note = tree.people.length == 1
        ? l10n.treeNoRelatives
        : tree.isCut
        ? l10n.treeCut
        : null;
    final side = isWide(context) ? 32.0 : AppSpace.page;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(side, 0, side, AppSpace.md),
          child: Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l10n.treePeople(tree.people.length), style: text.titleSmall),
              if (incomplete > 0)
                ActionChip(
                  key: const Key('tree-missing'),
                  avatar: Icon(
                    Icons.error_outline,
                    size: 18,
                    color: AppColors.of(context).warning,
                  ),
                  label: Text(l10n.treeIncomplete(incomplete)),
                  onPressed: _missing,
                )
              else
                Text(l10n.treeComplete, style: text.bodySmall),
              if (note != null) Text(note, style: text.bodySmall),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: ClipRect(
            child: FamilyTreeView(
              tree: tree,
              rootLabel: widget.staff ? l10n.treeSelected : l10n.treeYou,
              onPerson: _person,
              onMissingParent: _mayAddParent
                  ? (code) => _addParent(tree.root, code)
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

/// Everyone whose record is not complete, with what is missing.
class _MissingSheet extends StatelessWidget {
  const _MissingSheet({required this.tree});

  final FamilyTree tree;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              l10n.treeMissingTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          for (final p in tree.incomplete)
            ListTile(
              key: Key('tree-missing-${p.id}'),
              leading: PersonAvatar(
                name: p.person.name(lang),
                deceased: p.person.isDeceased,
              ),
              title: Text(p.person.name(lang)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (treeRelationText(l10n, tree, p.id, lang) case final r?)
                    Text(r),
                  PillRow([
                    for (final m in p.missingDetails)
                      StatusPill(
                        _missingLabel(l10n, m),
                        tone: PillTone.warning,
                      ),
                  ]),
                ],
              ),
              onTap: () => Navigator.pop(context, p),
            ),
        ],
      ),
    );
  }
}

/// One person of the tree: who they are, how they are connected, what is
/// missing, and for staff the way to their record. Pops with what to do.
class _PersonSheet extends ConsumerWidget {
  const _PersonSheet({
    required this.tree,
    required this.person,
    required this.staff,
    required this.onOpen,
    required this.onEdit,
    required this.onShowFrom,
    required this.onAddParent,
    required this.onAsk,
  });

  final FamilyTree tree;
  final TreePerson person;
  final bool staff;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onShowFrom;
  final void Function(String code) onAddParent;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final text = Theme.of(context).textTheme;
    final permissions = ref.watch(permissionsProvider);
    final p = person.person;
    final isRoot = p.id == tree.rootId;
    final path = tree.pathTo(p.id);
    final missing = [
      for (final m in MissingDetail.values)
        if (person.missing?.contains(m) ?? false) m,
    ];
    final opens = staff && p.inScope;
    final canEdit =
        opens && !p.isArchived && permissions.has(Permission.devoteeUpdate);
    final canAdd = opens && !p.isArchived && tree.canManage;
    final canAsk =
        !staff && isRoot && permissions.has(Permission.selfRequestChange);
    void run(VoidCallback action) => Navigator.pop(context, action);

    return SafeArea(
      child: ListView(
        key: const Key('tree-sheet'),
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Row(
            children: [
              PersonAvatar(
                name: p.name(lang),
                deceased: p.isDeceased,
                radius: 28,
              ),
              const SizedBox(width: AppSpace.page),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name(lang), style: text.titleLarge),
                    Text(
                      [
                        treeRelationText(l10n, tree, p.id, lang) ??
                            (staff ? l10n.treeSelected : l10n.treeYou),
                        if (person.age != null)
                          l10n.devoteeAgeYears(person.age!),
                        ?p.branch(lang),
                      ].join(', '),
                      style: text.bodySmall,
                    ),
                    PillRow([
                      if (p.isDeceased) StatusPill(l10n.devoteeDeceased),
                      if (p.isArchived) StatusPill(l10n.devoteeArchived),
                      if (staff && !p.inScope)
                        StatusPill(l10n.familyOutsideArea),
                    ]),
                  ],
                ),
              ),
            ],
          ),
          if (opens) ...[
            const SizedBox(height: AppSpace.page),
            FilledButton.icon(
              key: const Key('tree-open'),
              onPressed: () => run(onOpen),
              icon: const Icon(Icons.person_outline),
              label: Text(l10n.treeOpenProfile),
            ),
            if (canEdit) ...[
              const SizedBox(height: AppSpace.sm),
              OutlinedButton.icon(
                key: const Key('tree-edit'),
                onPressed: () => run(onEdit),
                icon: const Icon(Icons.edit_outlined),
                label: Text(l10n.treeEdit),
              ),
            ],
            if (!isRoot) ...[
              const SizedBox(height: AppSpace.sm),
              OutlinedButton.icon(
                key: const Key('tree-from-here'),
                onPressed: () => run(onShowFrom),
                icon: const Icon(Icons.account_tree_outlined),
                label: Text(l10n.treeShowFrom),
              ),
            ],
          ],
          if (canAsk) ...[
            const SizedBox(height: AppSpace.page),
            FilledButton.tonal(
              key: const Key('tree-ask'),
              onPressed: () => run(onAsk),
              child: Text(l10n.selfRequestChange),
            ),
          ],
          if (path.isNotEmpty) ...[
            const SizedBox(height: AppSpace.lg),
            Text(l10n.treeConnection, style: text.titleMedium),
            const SizedBox(height: AppSpace.sm),
            _ChainRow(name: tree.root.person.name(lang), first: true),
            for (final step in path)
              _ChainRow(
                name: step.person.person.name(lang),
                relation: step.relation.label(lang),
              ),
          ],
          if (missing.isNotEmpty) ...[
            const SizedBox(height: AppSpace.lg),
            Text(l10n.treeMissingTitle, style: text.titleMedium),
            for (final m in missing)
              ListTile(
                key: Key('tree-missing-detail-${m.code}'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.error_outline,
                  color: AppColors.of(context).warning,
                ),
                title: Text(_missingLabel(l10n, m)),
                trailing: m.isParent && canAdd
                    ? TextButton(
                        key: Key('tree-add-${m.code}'),
                        onPressed: () => run(() => onAddParent(m.code)),
                        child: Text(l10n.add),
                      )
                    : m.isParent && canAsk
                    ? TextButton(
                        key: Key('tree-add-${m.code}'),
                        onPressed: () => run(() => onAddParent(m.code)),
                        child: Text(l10n.treeAskOffice),
                      )
                    : null,
              ),
          ],
        ],
      ),
    );
  }
}

/// One link of the chain between the root and someone: "Father  Ramesh".
class _ChainRow extends StatelessWidget {
  const _ChainRow({required this.name, this.relation, this.first = false});

  final String name;
  final String? relation;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            first ? Icons.circle : Icons.subdirectory_arrow_right,
            size: first ? 10 : 18,
            color: first ? c.accent : c.muted,
          ),
          SizedBox(width: first ? 16 : 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  if (relation != null)
                    TextSpan(
                      text: '$relation: ',
                      style: TextStyle(color: c.text2),
                    ),
                  TextSpan(text: name),
                ],
              ),
              style: text.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
