import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/geo/geo_models.dart';
import '../../core/geo/geo_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart';
import '../geography/geography_screen.dart' show runAndReport;
import '../../shared/ui.dart';

/// Branches (ADM-01): list and add branches.
class BranchesScreen extends ConsumerWidget {
  const BranchesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final branches = ref.watch(branchesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.branchesTitle)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('branch-add'),
        icon: const Icon(Icons.add),
        label: Text(l10n.branchAdd),
        onPressed: () => _add(context, ref),
      ),
      body: AsyncView(
        value: branches,
        onRetry: () => ref.invalidate(branchesProvider),
        builder: (all) => all.isEmpty
            ? EmptyState(
                icon: Icons.account_tree_outlined,
                text: l10n.branchesEmpty,
              )
            : ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 96),
                children: [
                  for (final b in all)
                    ListTile(
                      key: Key('branch-${b.id}'),
                      leading: const IconDisc(Icons.account_tree_outlined),
                      title: Text(localName(b.name, b.nameGu, lang)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              b.code,
                              if (b.coverage.isEmpty)
                                l10n.branchNoCoverage
                              else
                                b.coverage
                                    .map(
                                      (c) => lang == 'gu'
                                          ? (c.fullNameGu ?? c.fullName)
                                          : c.fullName,
                                    )
                                    .join('; '),
                            ].join(', '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          PillRow([
                            if (!b.isActive) StatusPill(l10n.branchArchived),
                          ]),
                        ],
                      ),
                      onTap: () => context.go('/menu/branches/${b.id}'),
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final form = await showDialog<BranchForm>(
      context: context,
      builder: (_) => BranchDialog(title: l10n.branchAdd),
    );
    if (form == null || !context.mounted) return;
    await runAndReport(context, () async {
      await ref
          .read(geoRepositoryProvider)
          .createBranch(code: form.code!, name: form.name, nameGu: form.nameGu);
      ref.invalidate(branchesProvider);
    }, l10n.saved);
  }
}

/// One branch: name, open or archived, places it serves now and before.
class BranchDetailScreen extends ConsumerWidget {
  const BranchDetailScreen({required this.branchId, super.key});

  final String branchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final branches = ref.watch(branchesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.branchesTitle)),
      body: AsyncView(
        value: branches,
        onRetry: () => ref.invalidate(branchesProvider),
        builder: (all) {
          final b = all.where((x) => x.id == branchId).firstOrNull;
          if (b == null) {
            return EmptyState(
              icon: Icons.account_tree_outlined,
              text: l10n.branchesEmpty,
            );
          }
          return _BranchBody(branch: b);
        },
      ),
    );
  }
}

class _BranchBody extends ConsumerWidget {
  const _BranchBody({required this.branch});

  final Branch branch;

  void _refresh(WidgetRef ref) => ref
    ..invalidate(branchesProvider)
    ..invalidate(coverageHistoryProvider(branch.id));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final repo = ref.read(geoRepositoryProvider);
    final history = ref.watch(coverageHistoryProvider(branch.id));
    final dates = dateFormatOf(context);
    String place(BranchCoverage c) =>
        lang == 'gu' ? (c.fullNameGu ?? c.fullName) : c.fullName;

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 32),
      children: [
        ListTile(
          title: Text(
            localName(branch.name, branch.nameGu, lang),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          subtitle: Text(branch.code),
          trailing: IconButton(
            key: const Key('branch-edit'),
            tooltip: l10n.edit,
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              final form = await showDialog<BranchForm>(
                context: context,
                builder: (_) => BranchDialog(title: l10n.edit, initial: branch),
              );
              if (form == null || !context.mounted) return;
              await runAndReport(context, () async {
                await repo.updateBranch(
                  id: branch.id,
                  name: form.name,
                  nameGu: form.nameGu,
                  isActive: branch.isActive,
                );
                _refresh(ref);
              }, l10n.saved);
            },
          ),
        ),
        SectionCard(
          children: [
            SwitchListTile(
              key: const Key('branch-open'),
              title: Text(l10n.branchOpen),
              value: branch.isActive,
              onChanged: (v) => runAndReport(context, () async {
                await repo.updateBranch(
                  id: branch.id,
                  name: branch.name,
                  nameGu: branch.nameGu,
                  isActive: v,
                );
                _refresh(ref);
              }, l10n.saved),
            ),
          ],
        ),
        SectionCard(
          title: l10n.branchCoverage,
          action: branch.isActive
              ? TextButton.icon(
                  key: const Key('coverage-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.geoAdd),
                  onPressed: () async {
                    final hit = await showGeoPicker(context);
                    if (hit == null || !context.mounted) return;
                    await runAndReport(context, () async {
                      await repo.addCoverage(branch.id, hit.id);
                      _refresh(ref);
                    }, l10n.saved);
                  },
                )
              : null,
          children: [
            if (branch.coverage.isEmpty) EmptyRow(l10n.branchNoCoverage),
            for (final c in branch.coverage)
              ListTile(
                key: Key('coverage-${c.coverageId}'),
                leading: const Icon(Icons.place_outlined),
                title: Text(place(c)),
                subtitle: Text(l10n.branchSince(dates.format(c.validFrom))),
                trailing: IconButton(
                  key: Key('coverage-end-${c.coverageId}'),
                  tooltip: l10n.branchStopServing,
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(l10n.branchStopTitle(place(c))),
                        content: Text(l10n.branchStopBody),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: Text(l10n.cancel),
                          ),
                          FilledButton(
                            key: const Key('coverage-end-confirm'),
                            onPressed: () => Navigator.pop(context, true),
                            child: Text(l10n.branchStopServing),
                          ),
                        ],
                      ),
                    );
                    if (!(ok ?? false) || !context.mounted) return;
                    await runAndReport(context, () async {
                      await repo.endCoverage(c.coverageId);
                      _refresh(ref);
                    }, l10n.saved);
                  },
                ),
              ),
          ],
        ),
        ...switch (history) {
          AsyncValue(:final value?) when value.any((c) => !c.isOpen) => [
            SectionCard(
              title: l10n.branchHistory,
              children: [
                for (final c in value.where((c) => !c.isOpen))
                  ListTile(
                    leading: const Icon(Icons.history),
                    title: Text(place(c)),
                    subtitle: Text(
                      l10n.branchRange(
                        dates.format(c.validFrom),
                        dates.format(c.validTo!),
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

/// What the branch dialog returns. [code] is null when editing.
typedef BranchForm = ({String? code, String name, String? nameGu});

class BranchDialog extends StatefulWidget {
  const BranchDialog({required this.title, this.initial, super.key});

  final String title;
  final Branch? initial;

  @override
  State<BranchDialog> createState() => _BranchDialogState();
}

class _BranchDialogState extends State<BranchDialog> {
  final _code = TextEditingController();
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _nameGu = TextEditingController(text: widget.initial?.nameGu);
  bool _showErrors = false;

  bool get _creating => widget.initial == null;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _nameGu.dispose();
    super.dispose();
  }

  void _submit() {
    final codeOk = !_creating || isValidBranchCode(_code.text);
    if (!codeOk || _name.text.trim().isEmpty) {
      setState(() => _showErrors = true);
      return;
    }
    final gu = _nameGu.text.trim();
    Navigator.pop<BranchForm>(context, (
      code: _creating ? _code.text.trim().toUpperCase() : null,
      name: _name.text.trim(),
      nameGu: gu.isEmpty ? null : gu,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_creating)
              TextField(
                key: const Key('branch-code'),
                controller: _code,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: l10n.branchCode,
                  helperText: l10n.branchCodeHint,
                  errorText: _showErrors && !isValidBranchCode(_code.text)
                      ? l10n.branchCodeHint
                      : null,
                ),
              ),
            TextField(
              key: const Key('branch-name'),
              controller: _name,
              decoration: InputDecoration(
                labelText: l10n.geoName,
                errorText: _showErrors && _name.text.trim().isEmpty
                    ? l10n.geoNameRequired
                    : null,
              ),
            ),
            TextField(
              key: const Key('branch-name-gu'),
              controller: _nameGu,
              decoration: InputDecoration(labelText: l10n.geoNameGu),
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
          key: const Key('branch-submit'),
          onPressed: _submit,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
