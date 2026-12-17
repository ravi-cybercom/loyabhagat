import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/devotee/devotee_providers.dart';
import '../../core/lifecycle/lifecycle_models.dart';
import '../../core/lifecycle/lifecycle_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../devotees/devotee_dialogs.dart';
import 'lifecycle_dialogs.dart';
import 'lifecycle_labels.dart';

class _Header extends StatelessWidget {
  const _Header(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

/// Runs a change, refreshes the profile and says how it went.
Future<void> _run(
  BuildContext context,
  WidgetRef ref,
  String devoteeId,
  Future<void> Function() action,
  String done,
) async {
  try {
    await action();
    ref
      ..invalidate(devoteeDetailProvider(devoteeId))
      ..invalidate(lifeStatusProvider(devoteeId))
      ..invalidate(adminSectionProvider(devoteeId));
    if (context.mounted) showMessage(context, done);
  } catch (e) {
    if (context.mounted) showMessage(context, '$e');
  }
}

String _approx(AppLocalizations l10n, DateTime d, bool approximate) {
  final text = DateFormat.yMMMd().format(d);
  return approximate ? l10n.devoteeApproximate(text) : text;
}

/// Life status on the profile: death details, mark deceased (DEV-09),
/// restore to alive (Admin) and the history. Shows nothing for a living
/// devotee when the user can do nothing and there is no history.
class LifeStatusSection extends ConsumerWidget {
  const LifeStatusSection({
    required this.devoteeId,
    required this.devoteeName,
    this.dateOfBirth,
    super.key,
  });

  final String devoteeId;
  final String devoteeName;
  final DateTime? dateOfBirth;

  Future<void> _markDeceased(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final draft = await showDialog<DeathDraft>(
      context: context,
      builder: (_) => MarkDeceasedDialog(
        devoteeName: devoteeName,
        dateOfBirth: dateOfBirth,
      ),
    );
    if (draft == null || !context.mounted) return;
    await _run(
      context,
      ref,
      devoteeId,
      () =>
          ref.read(lifecycleRepositoryProvider).markDeceased(devoteeId, draft),
      l10n.lifeMarkDone,
    );
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(
        title: l10n.lifeRestore,
        message: l10n.lifeRestoreMessage,
        action: l10n.lifeRestore,
      ),
    );
    if (reason == null || !context.mounted) return;
    await _run(
      context,
      ref,
      devoteeId,
      () => ref
          .read(lifecycleRepositoryProvider)
          .restoreAlive(devoteeId, reason: reason),
      l10n.lifeRestoreDone,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final info = ref.watch(lifeStatusProvider(devoteeId)).value;
    if (info == null) return const SizedBox.shrink();
    if (!info.isDeceased && !info.canMarkDeceased && info.history.isEmpty) {
      return const SizedBox.shrink();
    }
    final date = DateFormat.yMMMd();
    final death = info.death;

    return Column(
      key: const Key('life-status-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(l10n.lifeStatusTitle),
        if (death != null)
          ListTile(
            key: const Key('life-death'),
            leading: const Icon(Icons.local_florist_outlined),
            title: Text(
              l10n.lifeDiedOn(
                _approx(l10n, death.dateOfDeath, death.isApproximate),
              ),
            ),
            subtitle: Text(
              [
                if (death.location != null) death.location!,
                if (death.notes != null) death.notes!,
                if (death.recordedBy != null && death.recordedAt != null)
                  l10n.lifeRecordedBy(
                    death.recordedBy!,
                    date.format(death.recordedAt!.toLocal()),
                  ),
              ].join('\n'),
            ),
            isThreeLine: death.location != null || death.notes != null,
          ),
        if (info.canMarkDeceased)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const Key('life-mark-deceased'),
                icon: const Icon(Icons.local_florist_outlined),
                label: Text(l10n.lifeMarkDeceased),
                onPressed: () => _markDeceased(context, ref),
              ),
            ),
          ),
        if (info.canRestore)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const Key('life-restore'),
                onPressed: () => _restore(context, ref),
                child: Text(l10n.lifeRestore),
              ),
            ),
          ),
        if (info.history.isNotEmpty)
          ExpansionTile(
            key: const Key('life-history'),
            title: Text(l10n.lifeHistory),
            children: [
              for (final h in info.history)
                ListTile(
                  dense: true,
                  title: Text(
                    h.isDeceased && h.dateOfDeath != null
                        ? l10n.lifeHistoryDeceased(
                            _approx(l10n, h.dateOfDeath!, h.isApproximate),
                          )
                        : l10n.lifeHistoryAlive,
                  ),
                  subtitle: Text(
                    [
                      date.format(h.changedAt.toLocal()),
                      if (h.changedBy != null) h.changedBy!,
                      if (h.reason != null) h.reason!,
                    ].join(' · '),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// The profile's Admin section: association status (DEV-10) and admin notes
/// (DEV-11). Left off entirely when the user may see neither.
class AdminSectionView extends ConsumerWidget {
  const AdminSectionView({required this.devoteeId, super.key});

  final String devoteeId;

  Future<void> _changeStatus(
    BuildContext context,
    WidgetRef ref,
    AssociationStatus current,
  ) async {
    final l10n = AppLocalizations.of(context);
    final choice = await showDialog<AssociationChoice>(
      context: context,
      builder: (_) => AssociationStatusDialog(current: current),
    );
    if (choice == null || !context.mounted) return;
    await _run(
      context,
      ref,
      devoteeId,
      () => ref
          .read(lifecycleRepositoryProvider)
          .setAssociationStatus(
            devoteeId,
            choice.status,
            reason: choice.reason,
            adminNotes: choice.adminNotes,
          ),
      l10n.associationChangeDone,
    );
  }

  Future<void> _addNote(
    BuildContext context,
    WidgetRef ref,
    bool canWriteAdminOnly,
  ) async {
    final l10n = AppLocalizations.of(context);
    final draft = await showDialog<NoteDraft>(
      context: context,
      builder: (_) => AddNoteDialog(canWriteAdminOnly: canWriteAdminOnly),
    );
    if (draft == null || !context.mounted) return;
    await _run(
      context,
      ref,
      devoteeId,
      () => ref
          .read(lifecycleRepositoryProvider)
          .addNote(
            devoteeId,
            type: draft.type,
            note: draft.note,
            visibility: draft.visibility,
          ),
      l10n.adminNoteAdded,
    );
  }

  Future<void> _removeNote(
    BuildContext context,
    WidgetRef ref,
    AdminNote note,
  ) async {
    final l10n = AppLocalizations.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(
        title: l10n.adminNoteRemove,
        message: l10n.adminNoteRemoveMessage,
        action: l10n.adminNoteRemove,
      ),
    );
    if (reason == null || !context.mounted) return;
    await _run(
      context,
      ref,
      devoteeId,
      () => ref
          .read(lifecycleRepositoryProvider)
          .removeNote(note.id, reason: reason),
      l10n.adminNoteRemoved,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final s = ref.watch(adminSectionProvider(devoteeId)).value;
    if (s == null || s.isEmpty) return const SizedBox.shrink();
    final date = DateFormat.yMMMd();
    final a = s.association;
    final theme = Theme.of(context);

    return Column(
      key: const Key('admin-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(l10n.adminSectionTitle),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(l10n.adminSectionHint, style: theme.textTheme.bodySmall),
        ),
        if (a != null) ...[
          ListTile(
            key: const Key('association-status'),
            leading: const Icon(Icons.verified_user_outlined),
            title: Text(l10n.associationStatus),
            subtitle: Text(
              [
                associationLabel(l10n, a.status),
                if (a.since != null)
                  l10n.devoteeSince(date.format(a.since!.toLocal())),
              ].join(' · '),
            ),
            trailing: s.canSetAssociation
                ? TextButton(
                    key: const Key('association-change'),
                    onPressed: () => _changeStatus(context, ref, a.status),
                    child: Text(l10n.associationChange),
                  )
                : null,
          ),
          if (a.history.isNotEmpty)
            ExpansionTile(
              key: const Key('association-history'),
              title: Text(l10n.associationHistory),
              children: [
                for (final h in a.history)
                  ListTile(
                    dense: true,
                    title: Text(
                      h.previousStatus == null
                          ? associationLabel(l10n, h.newStatus)
                          : '${associationLabel(l10n, h.previousStatus!)} → '
                                '${associationLabel(l10n, h.newStatus)}',
                    ),
                    subtitle: Text(
                      [
                        h.reason,
                        if (h.adminNotes != null) h.adminNotes!,
                        [
                          date.format(h.changedAt.toLocal()),
                          if (h.changedBy != null) h.changedBy!,
                        ].join(' · '),
                      ].join('\n'),
                    ),
                  ),
              ],
            ),
        ],
        if (s.notes != null) ...[
          ListTile(
            title: Text(l10n.adminNotesTitle),
            trailing: s.canWriteNote
                ? TextButton.icon(
                    key: const Key('admin-note-add'),
                    icon: const Icon(Icons.add),
                    label: Text(l10n.adminNoteAdd),
                    onPressed: () =>
                        _addNote(context, ref, s.canWriteAdminOnly),
                  )
                : null,
          ),
          if (s.notes!.isEmpty)
            ListTile(dense: true, title: Text(l10n.adminNoteNone)),
          for (final n in s.notes!)
            ListTile(
              key: Key('admin-note-${n.id}'),
              dense: true,
              leading: Icon(
                n.visibility == NoteVisibility.adminOnly
                    ? Icons.lock_outline
                    : Icons.group_outlined,
              ),
              title: Text(n.note),
              subtitle: Text(
                [
                  noteTypeLabel(l10n, n.type),
                  visibilityLabel(l10n, n.visibility),
                  date.format(n.createdAt.toLocal()),
                  if (n.createdBy != null) n.createdBy!,
                ].join(' · '),
              ),
              trailing: n.canRemove
                  ? IconButton(
                      key: Key('admin-note-remove-${n.id}'),
                      tooltip: l10n.adminNoteRemove,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _removeNote(context, ref, n),
                    )
                  : null,
            ),
        ],
      ],
    );
  }
}
