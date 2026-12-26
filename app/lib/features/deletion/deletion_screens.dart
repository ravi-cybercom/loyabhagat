import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/deletion/deletion_models.dart';
import '../../core/deletion/deletion_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../devotees/devotee_dialogs.dart';
import '../../shared/register_number.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';
import '../../shared/layout.dart';

String _date(BuildContext context, DateTime d) =>
    dateFormatOf(context).format(d);

/// "Delete my account" (Google Play requires it): any signed-in user can ask
/// for deletion and withdraw the request until an Admin decides.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      // Kept after a failure, so it can be sent again.
      if (mounted) _reason.clear();
      ref.invalidate(myDeletionProvider);
      if (mounted) showMessage(context, done);
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _request() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.delConfirmTitle),
        content: Text(l10n.delConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('del-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.delRequest),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final reason = _reason.text.trim();
    await _run(
      () => ref
          .read(deletionRepositoryProvider)
          .request(reason: reason.isEmpty ? null : reason),
      l10n.delSent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mine = ref.watch(myDeletionProvider);
    return PageScaffold(
      title: l10n.delTitle,
      maxWidth: PageSize.narrow,
      body: AsyncView(
        value: mine,
        onRetry: () => ref.invalidate(myDeletionProvider),
        builder: (request) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(l10n.delIntro),
            const SizedBox(height: 12),
            Text(l10n.delWhatHappens),
            const SizedBox(height: 24),
            if (request != null)
              Card(
                key: const Key('del-pending'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.delPendingTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.delPendingSince(
                          _date(context, request.requestedAt),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        key: const Key('del-withdraw'),
                        onPressed: _busy
                            ? null
                            : () => _run(
                                ref.read(deletionRepositoryProvider).withdraw,
                                l10n.delWithdrawn,
                              ),
                        child: Text(l10n.delWithdraw),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              TextField(
                key: const Key('del-reason'),
                controller: _reason,
                maxLines: 3,
                maxLength: 500,
                decoration: InputDecoration(labelText: l10n.delReasonLabel),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('del-request'),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: _busy ? null : _request,
                child: _busy ? const ButtonSpinner() : Text(l10n.delRequest),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Asks the Admin to confirm an erasure by typing a word. Returns the reason
/// when [needsReason], an empty string otherwise, or null when cancelled.
class EraseConfirmDialog extends StatefulWidget {
  const EraseConfirmDialog({
    required this.title,
    required this.message,
    this.needsReason = false,
    super.key,
  });

  final String title;
  final String message;
  final bool needsReason;

  @override
  State<EraseConfirmDialog> createState() => _EraseConfirmDialogState();
}

class _EraseConfirmDialogState extends State<EraseConfirmDialog> {
  final _word = TextEditingController();
  final _reason = TextEditingController();
  bool _missingReason = false;

  @override
  void dispose() {
    _word.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final word = l10n.delConfirmWord;
    final typed = _word.text.trim().toUpperCase() == word;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.message),
            if (widget.needsReason) ...[
              TextField(
                key: const Key('erase-reason'),
                controller: _reason,
                maxLines: 2,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: l10n.reason,
                  errorText: _missingReason ? l10n.reasonRequired : null,
                ),
              ),
            ],
            TextField(
              key: const Key('erase-word'),
              controller: _word,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l10n.delTypeToConfirm(word),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('erase-submit'),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: !typed
              ? null
              : () {
                  final reason = _reason.text.trim();
                  if (widget.needsReason && reason.isEmpty) {
                    setState(() => _missingReason = true);
                    return;
                  }
                  Navigator.pop(context, reason);
                },
          child: Text(l10n.delErase),
        ),
      ],
    );
  }
}

/// The Admin's queue of deletion requests (DEV-14).
class DeletionRequestsScreen extends ConsumerStatefulWidget {
  const DeletionRequestsScreen({super.key});

  @override
  ConsumerState<DeletionRequestsScreen> createState() =>
      _DeletionRequestsScreenState();
}

class _DeletionRequestsScreenState
    extends ConsumerState<DeletionRequestsScreen> {
  bool _done = false;
  bool _busy = false;

  void _reload() {
    ref
      ..invalidate(deletionRequestsProvider(false))
      ..invalidate(deletionRequestsProvider(true))
      ..invalidate(deletionCountProvider);
  }

  Future<void> _run(Future<void> Function() action) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showMessage(context, l10n.delDone);
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      _reload();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(DeletionRequest r, DeletionDecision decision) async {
    final l10n = AppLocalizations.of(context);
    final name = r.name ?? r.devoteeCode ?? '';
    String? note;
    switch (decision) {
      case DeletionDecision.erase:
        final ok = await showDialog<String>(
          context: context,
          builder: (_) => EraseConfirmDialog(
            title: l10n.delEraseTitle,
            message: r.devoteeId == null
                ? l10n.delEraseNoRecordMessage(name)
                : l10n.delEraseMessage(name),
          ),
        );
        if (ok == null) return;
      case DeletionDecision.accountOnly:
      case DeletionDecision.reject:
        note = await showDialog<String>(
          context: context,
          builder: (_) => ReasonDialog(
            title: decision == DeletionDecision.reject
                ? l10n.delRejectTitle
                : l10n.delKeepTitle,
            message: decision == DeletionDecision.reject
                ? l10n.delRejectMessage
                : l10n.delKeepMessage,
            action: decision == DeletionDecision.reject
                ? l10n.delReject
                : l10n.delKeepRecord,
          ),
        );
        if (note == null) return;
    }
    if (!mounted) return;
    await _run(
      () => ref
          .read(deletionRepositoryProvider)
          .review(r.id, decision, note: note),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final requests = ref.watch(deletionRequestsProvider(_done));
    return PageScaffold(
      title: l10n.delQueueTitle,
      body: Column(
        children: [
          Container(
            alignment: isWide(context)
                ? AlignmentDirectional.centerStart
                : Alignment.center,
            padding: const EdgeInsets.all(16),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text(
                    l10n.delWaiting,
                    key: const Key('del-tab-waiting'),
                  ),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(l10n.delDecided, key: const Key('del-tab-done')),
                ),
              ],
              selected: {_done},
              onSelectionChanged: (s) => setState(() => _done = s.first),
            ),
          ),
          Expanded(
            child: AsyncView(
              value: requests,
              onRetry: _reload,
              builder: (rows) => rows.isEmpty
                  ? EmptyState(
                      icon: Icons.inbox_outlined,
                      text: _done ? l10n.delNoneDecided : l10n.delNoneWaiting,
                    )
                  : RefreshIndicator(
                      onRefresh: () =>
                          ref.refresh(deletionRequestsProvider(_done).future),
                      child: ListView.builder(
                        key: const Key('del-list'),
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: rows.length,
                        itemBuilder: (context, i) => _RequestCard(
                          request: rows[i],
                          busy: _busy,
                          onDecide: (d) => _decide(rows[i], d),
                          onFinish: () => _run(
                            () => ref
                                .read(deletionRepositoryProvider)
                                .finish(rows[i].id),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.busy,
    required this.onDecide,
    required this.onFinish,
  });

  final DeletionRequest request;
  final bool busy;
  final void Function(DeletionDecision) onDecide;
  final VoidCallback onFinish;

  String _outcome(AppLocalizations l10n) => switch (request.status) {
    'withdrawn' => l10n.delOutcomeWithdrawn,
    'rejected' => l10n.delOutcomeRejected,
    _ =>
      request.outcome == 'erased'
          ? (request.source == 'admin'
                ? l10n.delFromProfile
                : l10n.delOutcomeErased)
          : l10n.delOutcomeAccountOnly,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final r = request;
    final theme = Theme.of(context);
    return Card(
      key: Key('del-card-${r.id}'),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PersonAvatar(name: r.name ?? ''),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Text(
                    r.name ?? r.devoteeCode ?? '—',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            DefaultTextStyle.merge(
              style: theme.textTheme.bodySmall,
              child: r.devoteeCode == null
                  ? Text(
                      '${l10n.delNoRecord}, '
                      '${l10n.delAskedOn(_date(context, r.requestedAt))}',
                    )
                  : RegisterLine(
                      code: r.devoteeCode!,
                      details: l10n.delAskedOn(_date(context, r.requestedAt)),
                    ),
            ),
            if (r.reason != null) ...[
              const SizedBox(height: 8),
              Text('“${r.reason}”'),
            ],
            if (!r.isPending) ...[
              const SizedBox(height: 8),
              Text(
                [
                  _outcome(l10n),
                  if (r.reviewedBy != null) r.reviewedBy!,
                  if (r.reviewedAt != null) _date(context, r.reviewedAt!),
                ].join(', '),
              ),
              if (r.reviewNote != null) Text(r.reviewNote!),
              if (r.cleanupPending) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.delCleanupPending,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                TextButton(
                  key: Key('del-finish-${r.id}'),
                  onPressed: busy ? null : onFinish,
                  child: Text(l10n.delFinish),
                ),
              ],
            ],
            if (r.isPending && r.isMine) ...[
              const SizedBox(height: 8),
              Text(l10n.delYourOwn, style: theme.textTheme.bodySmall),
            ],
            if (r.isPending && !r.isMine) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(
                    key: Key('del-erase-${r.id}'),
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.error,
                      foregroundColor: theme.colorScheme.onError,
                    ),
                    onPressed: busy
                        ? null
                        : () => onDecide(DeletionDecision.erase),
                    child: Text(l10n.delErase),
                  ),
                  if (r.devoteeId != null && r.hasLogin)
                    OutlinedButton(
                      key: Key('del-keep-${r.id}'),
                      onPressed: busy
                          ? null
                          : () => onDecide(DeletionDecision.accountOnly),
                      child: Text(l10n.delKeepRecord),
                    ),
                  TextButton(
                    key: Key('del-reject-${r.id}'),
                    onPressed: busy
                        ? null
                        : () => onDecide(DeletionDecision.reject),
                    child: Text(l10n.delReject),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
