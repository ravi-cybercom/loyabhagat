import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/family/family_models.dart';
import '../../core/family/family_providers.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../devotees/devotee_dialogs.dart';
import '../geography/geo_widgets.dart' show languageOf;
import 'family_widgets.dart';
import '../../shared/ui.dart';

/// The family list (FAM-01): search, a branch filter and "New family".
class FamiliesScreen extends ConsumerStatefulWidget {
  const FamiliesScreen({super.key});

  @override
  ConsumerState<FamiliesScreen> createState() => _FamiliesScreenState();
}

class _FamiliesScreenState extends ConsumerState<FamiliesScreen> {
  Timer? _debounce;
  String _query = '';
  String? _branchId;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onQuery(String v) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => setState(() => _query = v.trim()),
    );
  }

  Future<void> _create() async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => const FamilyFormDialog(),
    );
    if (id == null || !mounted) return;
    ref.invalidate(familyListProvider);
    showMessage(context, AppLocalizations.of(context).familyCreated);
    unawaited(context.push('/families/$id'));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final canManage = ref
        .watch(permissionsProvider)
        .has(Permission.familyManage);
    final key = (query: _query, branchId: _branchId);
    final list = ref.watch(familyListProvider(key));
    final branches = ref.watch(myBranchesProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navFamilies)),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              key: const Key('family-add'),
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: Text(l10n.familyNew),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              key: const Key('families-search'),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.familiesSearch,
              ),
              onChanged: _onQuery,
            ),
          ),
          if (branches.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: DropdownButtonFormField<String?>(
                key: const Key('families-branch'),
                initialValue: _branchId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.familyBranch),
                items: [
                  DropdownMenuItem(child: Text(l10n.familiesAllBranches)),
                  for (final b in branches)
                    DropdownMenuItem(
                      value: b.id,
                      child: Text(localName(b.name, b.nameGu, lang)),
                    ),
                ],
                onChanged: (v) => setState(() => _branchId = v),
              ),
            ),
          Expanded(
            child: AsyncView(
              value: list,
              onRetry: () => ref.invalidate(familyListProvider(key)),
              builder: (page) {
                if (page.items.isEmpty) {
                  return Center(
                    child: Text(
                      _query.isEmpty && _branchId == null
                          ? l10n.familiesEmpty
                          : l10n.familiesNoMatch,
                    ),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.only(bottom: 88),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                      child: Text(l10n.familiesCount(page.total)),
                    ),
                    for (final f in page.items)
                      ListTile(
                        key: Key('family-${f.id}'),
                        leading: CircleAvatar(
                          backgroundColor: AppColors.of(context).raised,
                          foregroundColor: AppColors.of(context).text2,
                          child: const Icon(Icons.family_restroom),
                        ),
                        title: Text(f.displayName(lang)),
                        subtitle: Text(
                          [
                            f.code,
                            if (f.branchName != null)
                              localName(f.branchName!, f.branchNameGu, lang),
                            l10n.familyMembersCount(f.memberCount),
                            if (f.headName != null)
                              l10n.familyHeadLine(f.headName!),
                          ].join(', '),
                        ),
                        onTap: () => context.push('/families/${f.id}'),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// One family (FAM-02): its members with how each is related to the head
/// (or another member), their current and earlier addresses, and the members
/// who have left.
class FamilyDetailScreen extends ConsumerStatefulWidget {
  const FamilyDetailScreen({
    required this.familyId,
    this.forDevoteeId,
    super.key,
  });

  final String familyId;

  /// Whose relations the members are shown as; the head when null.
  final String? forDevoteeId;

  @override
  ConsumerState<FamilyDetailScreen> createState() => _FamilyDetailScreenState();
}

class _FamilyDetailScreenState extends ConsumerState<FamilyDetailScreen> {
  late String? _forId = widget.forDevoteeId;

  ({String id, String? forDevoteeId}) get _key =>
      (id: widget.familyId, forDevoteeId: _forId);

  void _refresh() {
    ref
      ..invalidate(familyDetailProvider)
      ..invalidate(familyListProvider)
      ..invalidate(devoteeFamilyProvider);
  }

  Future<void> _edit(FamilyDetail f) async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => FamilyFormDialog(family: f),
    );
    if (id == null || !mounted) return;
    _refresh();
    showMessage(context, AppLocalizations.of(context).saved);
  }

  Future<void> _addMember(FamilyDetail f) async {
    final l10n = AppLocalizations.of(context);
    final picked = await pickDevotee(context, title: l10n.familyPickMember);
    if (picked == null || !mounted) return;
    final choice = await showDialog<MembershipChoice>(
      context: context,
      builder: (_) => MembershipChoiceDialog(name: picked.fullName),
    );
    if (choice == null || !mounted) return;
    await runFamilyAction(
      context,
      () => ref
          .read(familyRepositoryProvider)
          .addMember(
            f.id,
            picked.id,
            membershipType: choice.type,
            makePrimary: choice.makePrimary ? true : null,
          ),
      _refresh,
      l10n.saved,
    );
  }

  Future<void> _memberAction(
    FamilyDetail f,
    FamilyMember m,
    String action,
  ) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(familyRepositoryProvider);
    switch (action) {
      case 'head':
        await runFamilyAction(
          context,
          () => repo.updateFamily(
            f.id,
            name: f.name,
            nameGu: f.nameGu,
            branchId: f.branchId!,
            headDevoteeId: m.person.id,
            notes: f.notes,
          ),
          _refresh,
          l10n.saved,
        );
      case 'primary':
        await runFamilyAction(
          context,
          () => repo.setPrimary(m.membershipId),
          _refresh,
          l10n.saved,
        );
      case 'leave':
        final reason = await showDialog<String>(
          context: context,
          builder: (_) => ReasonDialog(
            title: l10n.familyEndMemberTitle(m.person.fullName),
            message: l10n.familyEndMemberMessage,
            action: l10n.familyEndMember,
          ),
        );
        if (reason == null || !mounted) return;
        if (m.person.id == _forId) setState(() => _forId = null);
        await runFamilyAction(
          context,
          () => repo.endMembership(m.membershipId, reason: reason),
          _refresh,
          l10n.saved,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(familyDetailProvider(_key));
    final f = detail.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(f?.code ?? l10n.navFamilies),
        actions: [
          if (f != null && f.canManage)
            IconButton(
              key: const Key('family-edit'),
              tooltip: l10n.edit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _edit(f),
            ),
        ],
      ),
      floatingActionButton: f != null && f.canManage
          ? FloatingActionButton.extended(
              key: const Key('family-add-member'),
              onPressed: () => _addMember(f),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: Text(l10n.familyAddMember),
            )
          : null,
      body: AsyncView(
        value: detail,
        onRetry: () => ref.invalidate(familyDetailProvider(_key)),
        builder: (f) => _FamilyBody(
          family: f,
          onSeenFrom: (id) => setState(() => _forId = id),
          onMemberAction: f.canManage
              ? (m, action) => _memberAction(f, m, action)
              : null,
        ),
      ),
    );
  }
}

class _FamilyBody extends StatelessWidget {
  const _FamilyBody({
    required this.family,
    required this.onSeenFrom,
    required this.onMemberAction,
  });

  final FamilyDetail family;
  final ValueChanged<String?> onSeenFrom;
  final void Function(FamilyMember m, String action)? onMemberAction;

  String? _relation(AppLocalizations l10n, String lang, Relation? r) {
    if (r == null) return null;
    if (r.isSelf) return l10n.familySelf;
    final via = r.via(lang);
    return r.derived && via != null
        ? l10n.familyThrough(r.label(lang), via)
        : r.label(lang);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final theme = Theme.of(context);
    final f = family;
    final date = dateFormatOf(context);
    final seenFrom = f.members
        .where((m) => m.person.id == f.forDevoteeId)
        .firstOrNull;

    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        ListTile(
          title: Text(f.displayName(lang), style: theme.textTheme.titleLarge),
          subtitle: Text(
            [
              if (f.nameGu != null) lang == 'gu' ? f.name : f.nameGu!,
              if (f.branchName != null)
                localName(f.branchName!, f.branchNameGu, lang),
              if (f.head != null)
                l10n.familyHeadLine(f.head!.person.name(lang)),
            ].join(', '),
          ),
        ),
        if (f.notes != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(f.notes!),
          ),
        FamilyHeader(l10n.familyMembers),
        if (f.members.length > 1)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<String?>(
              key: const Key('family-seen-from'),
              initialValue: seenFrom?.person.id,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: seenFrom == null
                    ? l10n.familySeenFrom('…')
                    : l10n.familySeenFrom(seenFrom.person.name(lang)),
              ),
              items: [
                for (final m in f.members)
                  DropdownMenuItem(
                    value: m.person.id,
                    child: Text(m.person.name(lang)),
                  ),
              ],
              onChanged: onSeenFrom,
            ),
          ),
        if (f.members.isEmpty)
          ListTile(dense: true, title: Text(l10n.familyNoMembers)),
        for (final m in f.members)
          FamilyPersonTile(
            key: Key('family-member-${m.person.id}'),
            person: m.person,
            relation: _relation(l10n, lang, m.relation),
            lines: [
              membershipTypeLabel(l10n, m.membershipType),
              if (m.person.id == f.headDevoteeId) l10n.familyIsHead,
              if (m.isPrimary) l10n.familyPrimary,
              if (m.person.currentAddress != null)
                l10n.familyCurrentAddress(m.person.currentAddress!.text(lang)),
              if (m.person.previousAddress != null)
                l10n.familyPreviousAddress(
                  m.person.previousAddress!.text(lang),
                ),
            ],
            trailing: onMemberAction == null
                ? null
                : PopupMenuButton<String>(
                    key: Key('family-member-menu-${m.person.id}'),
                    onSelected: (v) => onMemberAction!(m, v),
                    itemBuilder: (_) => [
                      if (m.person.id != f.headDevoteeId)
                        PopupMenuItem(
                          key: const Key('family-member-head'),
                          value: 'head',
                          child: Text(l10n.familySetHead),
                        ),
                      if (!m.isPrimary && m.person.inScope)
                        PopupMenuItem(
                          key: const Key('family-member-primary'),
                          value: 'primary',
                          child: Text(l10n.familyMakePrimary),
                        ),
                      PopupMenuItem(
                        key: const Key('family-member-leave'),
                        value: 'leave',
                        child: Text(l10n.familyEndMember),
                      ),
                    ],
                  ),
          ),
        if (f.history.isNotEmpty)
          ExpansionTile(
            key: const Key('family-history'),
            title: Text(l10n.familyPastMembers(f.history.length)),
            children: [
              for (final m in f.history)
                FamilyPersonTile(
                  person: m.person,
                  lines: [
                    membershipTypeLabel(l10n, m.membershipType),
                    if (m.validTo != null)
                      m.validFrom == null
                          ? date.format(m.validTo!)
                          : l10n.devoteeFromTo(
                              date.format(m.validFrom!),
                              date.format(m.validTo!),
                            ),
                    if (m.endReason != null) l10n.familyLeft(m.endReason!),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}
