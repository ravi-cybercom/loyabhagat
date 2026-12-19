import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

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

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (d != null &&
              ref.watch(permissionsProvider).has(Permission.devoteeHistoryRead))
            IconButton(
              key: const Key('devotee-history'),
              tooltip: l10n.histTitle,
              icon: const Icon(Icons.history),
              onPressed: () => context.go('/devotees/${d.id}/history'),
            ),
          if (d != null && d.canEdit && !d.isArchived)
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
      ),
      body: AsyncView(
        value: detail,
        onRetry: () => ref.invalidate(devoteeDetailProvider(widget.devoteeId)),
        builder: (d) => _Body(
          devotee: d,
          onChangeBranch: d.canEdit && !d.isArchived
              ? () => _changeBranch(d)
              : null,
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.devotee, required this.onChangeBranch});

  final DevoteeDetail devotee;
  final VoidCallback? onChangeBranch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final d = devotee;
    final p = d.personal;
    final date = DateFormat.yMMMd();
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

    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              ProfilePhoto(devoteeId: d.id, readOnly: d.isArchived, radius: 36),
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
                      details: d.age == null
                          ? ''
                          : l10n.devoteeAgeYears(d.age!),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (d.isArchived || d.lifeStatus == 'deceased')
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                if (d.isArchived)
                  Chip(
                    key: const Key('devotee-archived-badge'),
                    label: Text(
                      d.archiveReason == null
                          ? l10n.devoteeArchived
                          : '${l10n.devoteeArchived}: ${d.archiveReason}',
                    ),
                  ),
                if (d.lifeStatus == 'deceased')
                  Chip(
                    key: const Key('devotee-deceased-badge'),
                    avatar: const Icon(Icons.local_florist_outlined, size: 18),
                    label: Text(l10n.devoteeDeceased),
                  ),
              ],
            ),
          ),
        _Section(l10n.devoteeOverview),
        for (final (label, value) in overview)
          if (value != null && value.isNotEmpty)
            _Fact(label: label, value: value),
        _Section(l10n.devoteeContacts),
        if (p.contacts.isEmpty)
          ListTile(dense: true, title: Text(l10n.devoteeNoContacts)),
        for (final c in p.contacts) _ContactTile(contact: c),
        if (p.languages.isNotEmpty) ...[
          _Section(l10n.devoteeLanguages),
          _LanguagesLine(codes: p.languages),
        ],
        _Section(l10n.devoteeBranch),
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
          trailing: onChangeBranch == null
              ? null
              : TextButton(
                  key: const Key('devotee-change-branch'),
                  onPressed: onChangeBranch,
                  child: Text(l10n.devoteeChangeBranch),
                ),
        ),
        if (d.branchHistory.length > 1)
          ExpansionTile(
            key: const Key('devotee-branch-history'),
            title: Text(l10n.devoteeBranchHistory),
            children: [
              for (final b in d.branchHistory)
                ListTile(
                  dense: true,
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
        AddressesSection(devoteeId: d.id, readOnly: d.isArchived),
        DevoteeFamilySection(
          devoteeId: d.id,
          devoteeName: d.fullName,
          isAlive: d.lifeStatus != 'deceased',
        ),
        SantSevaSection(devoteeId: d.id),
        if (p.notes != null && p.notes!.isNotEmpty) ...[
          _Section(l10n.devoteeNotes),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(p.notes!),
          ),
        ],
        LifeStatusSection(
          devoteeId: d.id,
          devoteeName: d.fullName,
          dateOfBirth: p.dateOfBirth,
        ),
        CategorySection(devoteeId: d.id),
        AdminSectionView(devoteeId: d.id),
      ],
    );
  }
}

/// A label over its value; the value is what people came for, so it gets
/// the body size and the label steps back.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.bodySmall),
          Text(value, style: t.bodyLarge),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 32, 16, 8),
    child: Text(title, style: AppTheme.sectionStyle(context)),
  );
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({required this.contact});

  final Contact contact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = contact;
    final digits = c.value.replaceAll('+', '');
    return ListTile(
      dense: true,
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
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: c.value)),
            ),
          if (c.isWhatsapp)
            IconButton(
              tooltip: l10n.devoteeContactWhatsapp,
              icon: const Icon(Icons.chat_outlined),
              onPressed: () => launchUrl(
                Uri.https('wa.me', '/$digits'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          if (c.type == ContactType.email)
            IconButton(
              tooltip: l10n.devoteeEmail,
              icon: const Icon(Icons.send_outlined),
              onPressed: () => launchUrl(Uri(scheme: 'mailto', path: c.value)),
            ),
        ],
      ),
    );
  }
}

class _LanguagesLine extends ConsumerWidget {
  const _LanguagesLine({required this.codes});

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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(names.join(', ')),
    );
  }
}
