import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/deletion/deletion_providers.dart';
import '../../core/devotee/devotee_models.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/family/family_providers.dart';
import '../../core/lifecycle/lifecycle_providers.dart';
import '../../core/lookups/lookups_providers.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../addresses/addresses_section.dart';
import '../deletion/deletion_screens.dart';
import '../families/devotee_family_section.dart';
import '../photos/photo_widgets.dart';
import '../geography/geo_widgets.dart';
import '../lifecycle/lifecycle_sections.dart';
import '../lookups/devotee_lookup_sections.dart';
import 'devotee_dialogs.dart';
import 'devotee_labels.dart';
import '../../app/theme.dart';
import '../../shared/register_number.dart';
import '../../shared/ui.dart';
import '../../shared/launch.dart';
import '../../shared/layout.dart';

/// Devotee profile (DEV-02).
class DevoteeProfileScreen extends ConsumerStatefulWidget {
  const DevoteeProfileScreen({required this.devoteeId, super.key});

  final String devoteeId;

  @override
  ConsumerState<DevoteeProfileScreen> createState() =>
      _DevoteeProfileScreenState();
}

class _DevoteeProfileScreenState extends ConsumerState<DevoteeProfileScreen> {
  void _reload() {
    ref
      ..invalidate(devoteeDetailProvider(widget.devoteeId))
      ..invalidate(lifeStatusProvider(widget.devoteeId))
      ..invalidate(adminSectionProvider(widget.devoteeId))
      ..invalidate(devoteeCategoryProvider(widget.devoteeId))
      ..invalidate(devoteeSantSevaProvider(widget.devoteeId))
      ..invalidate(devoteeFamilyProvider(widget.devoteeId));
  }

  Future<void> _edit() async {
    final saved = await context.push<bool>(
      '/devotees/${widget.devoteeId}/edit',
    );
    if (saved == true && mounted) _reload();
  }

  Future<void> _changeBranch(DevoteeDetail d) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => ChangeBranchDialog(devotee: d),
    );
    if (done == true && mounted) {
      _reload();
      showMessage(context, AppLocalizations.of(context).devoteeBranchChanged);
    }
  }

  Future<void> _archive(DevoteeDetail d) async {
    final l10n = AppLocalizations.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(
        title: l10n.devoteeArchiveTitle,
        message: l10n.devoteeArchiveMessage,
        action: l10n.devoteeArchive,
      ),
    );
    if (reason == null || !mounted) return;
    await _run(
      () => ref.read(devoteeRepositoryProvider).archive(d.id, reason),
      l10n.devoteeArchiveDone,
    );
  }

  Future<void> _restore(DevoteeDetail d) => _run(
    () => ref.read(devoteeRepositoryProvider).restore(d.id),
    AppLocalizations.of(context).devoteeRestoreDone,
  );

  Future<void> _erase(DevoteeDetail d) async {
    final l10n = AppLocalizations.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => EraseConfirmDialog(
        title: l10n.delEraseTitle,
        message:
            '${l10n.delEraseMessage(d.code)}\n\n${l10n.delProfileEraseMessage}',
        needsReason: true,
      ),
    );
    if (reason == null || !mounted) return;
    try {
      await ref
          .read(deletionRepositoryProvider)
          .eraseDevotee(d.id, reason: reason);
      if (!mounted) return;
      showMessage(context, l10n.delErased);
      context.go('/devotees');
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (!mounted) return;
      _reload();
      showMessage(context, done);
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(devoteeDetailProvider(widget.devoteeId));
    final d = detail.value;
    final canErase =
        d != null &&
        ref.watch(permissionsProvider).has(Permission.devoteeErase);

    return PageScaffold(
      title: l10n.devoteeProfile,
      actions: [
        if (d != null &&
            ref.watch(permissionsProvider).has(Permission.devoteeHistoryRead))
          IconButton(
            key: const Key('devotee-history'),
            tooltip: l10n.histTitle,
            icon: const Icon(Icons.history),
            onPressed: () => context.push('/devotees/${d.id}/history'),
          ),
        if (d != null && d.canEdit && !d.isArchived && !isWide(context))
          IconButton(
            key: const Key('devotee-edit'),
            tooltip: l10n.edit,
            icon: const Icon(Icons.edit_outlined),
            onPressed: _edit,
          ),
        if (d != null && (d.canArchive || canErase))
          PopupMenuButton<String>(
            key: const Key('devotee-more-actions'),
            onSelected: (v) => switch (v) {
              'archive' => _archive(d),
              'erase' => _erase(d),
              _ => _restore(d),
            },
            itemBuilder: (_) => [
              if (d.canArchive && d.isArchived)
                PopupMenuItem(
                  key: const Key('devotee-restore'),
                  value: 'restore',
                  child: Text(l10n.devoteeRestore),
                )
              else if (d.canArchive)
                PopupMenuItem(
                  key: const Key('devotee-archive'),
                  value: 'archive',
                  child: Text(l10n.devoteeArchive),
                ),
              if (canErase)
                PopupMenuItem(
                  key: const Key('devotee-erase'),
                  value: 'erase',
                  child: Text(l10n.delProfileErase),
                ),
            ],
          ),
      ],
      body: AsyncView(
        value: detail,
        onRetry: () => ref.invalidate(devoteeDetailProvider(widget.devoteeId)),
        builder: (d) => _Body(
          devotee: d,
          onEdit: d.canEdit && !d.isArchived ? _edit : null,
          onChangeBranch: d.canEdit && !d.isArchived
              ? () => _changeBranch(d)
              : null,
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.devotee,
    required this.onChangeBranch,
    required this.onEdit,
  });

  final DevoteeDetail devotee;
  final VoidCallback? onChangeBranch;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final d = devotee;
    final p = d.personal;
    final date = dateFormatOf(context);
    final theme = Theme.of(context);
    final otherName = lang == 'gu' ? d.fullName : d.fullNameGu;
    final name = lang == 'gu' && (d.fullNameGu?.isNotEmpty ?? false)
        ? d.fullNameGu!
        : d.fullName;

    String? dob() {
      if (p.dateOfBirth == null) return null;
      final text = date.format(p.dateOfBirth!);
      return p.dobIsApproximate ? l10n.devoteeApproximate(text) : text;
    }

    String? joined() {
      if (p.joinedOn == null) return null;
      final text = date.format(p.joinedOn!);
      return d.yearsAssociated == null
          ? text
          : '$text (${l10n.devoteeYears(d.yearsAssociated!)})';
    }

    final overview = <(String, String?)>[
      (l10n.devoteeFather, p.fatherName),
      (l10n.devoteeGender, genderLabel(l10n, p.gender)),
      (l10n.devoteeDob, dob()),
      (l10n.devoteeBloodGroup, p.bloodGroup),
      (l10n.devoteeEducation, p.education),
      (l10n.devoteeOccupation, p.occupation),
      (l10n.devoteeJoinedOn, joined()),
      (l10n.devoteeJoinedThrough, d.joinedThroughName ?? p.joinedThroughText),
      (
        l10n.devoteeVehicles,
        p.vehicles.isEmpty
            ? null
            : [
                for (final e in p.vehicles.entries)
                  '${vehicleLabel(l10n, e.key)}: ${e.value}',
              ].join(', '),
      ),
    ];

    final wide = isWide(context);
    final person = Row(
      children: [
        ProfilePhoto(
          devoteeId: d.id,
          name: name,
          deceased: d.lifeStatus == 'deceased',
          readOnly: d.isArchived,
          radius: 36,
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: theme.textTheme.headlineMedium),
              if (otherName != null && otherName.isNotEmpty)
                Text(otherName, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 6),
              RegisterLine(
                code: d.code,
                details: d.age == null ? '' : l10n.devoteeAgeYears(d.age!),
              ),
              PillRow([
                if (d.isArchived)
                  StatusPill(
                    key: const Key('devotee-archived-badge'),
                    d.archiveReason == null
                        ? l10n.devoteeArchived
                        : '${l10n.devoteeArchived}: ${d.archiveReason}',
                    tone: PillTone.warning,
                    icon: Icons.inventory_2_outlined,
                  ),
                if (d.lifeStatus == 'deceased')
                  StatusPill(
                    key: const Key('devotee-deceased-badge'),
                    l10n.devoteeDeceased,
                    icon: Icons.local_florist_outlined,
                  ),
              ]),
            ],
          ),
        ),
      ],
    );

    // The parts in the order a phone shows them. On a computer the short
    // ones, marked true, stand in the narrow column.
    final parts = <(bool, Widget)>[
      (
        false,
        SectionCard(
          title: l10n.devoteeOverview,
          children: [
            for (final (label, value) in overview)
              if (value != null && value.isNotEmpty)
                FactRow(label: label, value: value),
            if (p.languages.isNotEmpty)
              _LanguagesFact(label: l10n.devoteeLanguages, codes: p.languages),
          ],
        ),
      ),
      (
        true,
        SectionCard(
          title: l10n.devoteeContacts,
          children: [
            if (p.contacts.isEmpty) EmptyRow(l10n.devoteeNoContacts),
            for (final c in p.contacts) _ContactTile(contact: c),
          ],
        ),
      ),
      (
        true,
        SectionCard(
          title: l10n.devoteeBranch,
          action: onChangeBranch == null
              ? null
              : TextButton(
                  key: const Key('devotee-change-branch'),
                  onPressed: onChangeBranch,
                  child: Text(l10n.devoteeChangeBranch),
                ),
          children: [
            ListTile(
              key: const Key('devotee-branch'),
              leading: const Icon(Icons.account_tree_outlined),
              title: Text(
                d.branch == null
                    ? l10n.devoteeNoBranch
                    : localName(d.branch!.name, d.branch!.nameGu, lang),
              ),
              subtitle: d.branch == null
                  ? null
                  : Text(l10n.devoteeSince(date.format(d.branch!.validFrom))),
            ),
            if (d.branchHistory.length > 1)
              ExpansionTile(
                key: const Key('devotee-branch-history'),
                title: Text(l10n.devoteeBranchHistory),
                children: [
                  for (final b in d.branchHistory)
                    ListTile(
                      title: Text(localName(b.name, b.nameGu, lang)),
                      subtitle: Text(
                        [
                          b.validTo == null
                              ? l10n.devoteeSince(date.format(b.validFrom))
                              : l10n.devoteeFromTo(
                                  date.format(b.validFrom),
                                  date.format(b.validTo!),
                                ),
                          if (b.reason != null) b.reason!,
                        ].join(', '),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
      (false, AddressesSection(devoteeId: d.id, readOnly: d.isArchived)),
      (
        false,
        DevoteeFamilySection(
          devoteeId: d.id,
          devoteeName: d.fullName,
          isAlive: d.lifeStatus != 'deceased',
        ),
      ),
      (false, SantSevaSection(devoteeId: d.id)),
      if (p.notes != null && p.notes!.isNotEmpty)
        (
          false,
          SectionCard(
            title: l10n.devoteeNotes,
            padding: const EdgeInsets.all(AppSpace.page),
            children: [Text(p.notes!)],
          ),
        ),
      (
        true,
        LifeStatusSection(
          devoteeId: d.id,
          devoteeName: d.fullName,
          dateOfBirth: p.dateOfBirth,
        ),
      ),
      (true, CategorySection(devoteeId: d.id)),
      (true, AdminSectionView(devoteeId: d.id)),
    ];
    return SectionColumns(
      bottom: wide ? 32 : 88,
      header: wide
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Row(
                    children: [
                      Expanded(child: person),
                      const SizedBox(width: AppSpace.page),
                      _QuickActions(devotee: d, onEdit: onEdit),
                    ],
                  ),
                ),
              ),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: person,
            ),
      aside: {
        for (final (i, (aside, _)) in parts.indexed)
          if (aside) i,
      },
      children: [for (final (_, part) in parts) part],
    );
  }
}

/// Ways to reach the devotee, and Edit, beside the name on a computer.
class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.devotee, required this.onEdit});

  final DevoteeDetail devotee;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final contacts = devotee.personal.contacts;
    final alive = devotee.lifeStatus != 'deceased';
    final phone =
        contacts.where((c) => c.type.isPhone && c.isPrimary).firstOrNull ??
        contacts.where((c) => c.type.isPhone).firstOrNull;
    final whatsapp = contacts.where((c) => c.isWhatsapp).firstOrNull;
    final email = contacts
        .where((c) => c.type == ContactType.email)
        .firstOrNull;
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      children: [
        if (alive && phone != null)
          OutlinedButton.icon(
            key: const Key('quick-call'),
            icon: const Icon(Icons.call_outlined, size: 18),
            label: Text(l10n.devoteeCall),
            onPressed: () => callNumber(context, phone.value),
          ),
        if (alive && whatsapp != null)
          OutlinedButton.icon(
            key: const Key('quick-whatsapp'),
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: Text(l10n.devoteeContactWhatsapp),
            onPressed: () => openWhatsapp(context, whatsapp.value),
          ),
        if (alive && email != null)
          OutlinedButton.icon(
            key: const Key('quick-email'),
            icon: const Icon(Icons.mail_outline, size: 18),
            label: Text(l10n.devoteeEmail),
            onPressed: () => writeEmail(context, email.value),
          ),
        if (onEdit != null)
          FilledButton.icon(
            key: const Key('devotee-edit'),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(l10n.edit),
            onPressed: onEdit,
          ),
      ],
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({required this.contact});

  final Contact contact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = contact;
    return ListTile(
      leading: Icon(switch (c.type) {
        ContactType.mobile => Icons.smartphone,
        ContactType.landline => Icons.phone,
        ContactType.email => Icons.email_outlined,
      }),
      title: Text(c.type.isPhone ? formatPhone(c.value) : c.value),
      subtitle: Text(
        [
          contactTypeLabel(l10n, c.type),
          if (c.isPrimary) l10n.devoteeContactPrimary,
          if (c.isWhatsapp) l10n.devoteeContactWhatsapp,
        ].join(', '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (c.type.isPhone)
            IconButton(
              tooltip: l10n.devoteeCall,
              icon: const Icon(Icons.call_outlined),
              onPressed: () => callNumber(context, c.value),
            ),
          if (c.isWhatsapp)
            IconButton(
              tooltip: l10n.devoteeContactWhatsapp,
              icon: const Icon(Icons.chat_outlined),
              onPressed: () => openWhatsapp(context, c.value),
            ),
          if (c.type == ContactType.email)
            IconButton(
              tooltip: l10n.devoteeEmail,
              icon: const Icon(Icons.send_outlined),
              onPressed: () => writeEmail(context, c.value),
            ),
        ],
      ),
    );
  }
}

class _LanguagesFact extends ConsumerWidget {
  const _LanguagesFact({required this.label, required this.codes});

  final String label;
  final List<String> codes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = languageOf(context);
    final all = ref.watch(languagesProvider).value ?? const [];
    final names = [
      for (final code in codes)
        all
                .where((l) => l.code == code)
                .map((l) => lang == 'gu' ? l.nameGu : l.name)
                .firstOrNull ??
            code,
    ];
    return FactRow(label: label, value: names.join(', '));
  }
}
