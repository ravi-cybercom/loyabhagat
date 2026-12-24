import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/address/address_models.dart';
import '../../core/address/address_providers.dart';
import '../../core/devotee/devotee_models.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/family/family_models.dart';
import '../../core/family/family_providers.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart' show languageOf;
import 'family_widgets.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';

/// Records a marriage (FAM-05) for the devotee whose profile it was opened
/// from. In one step it adds husband and wife, can move the moving spouse
/// into a family (their birth family stays, no longer their main one) and to
/// another branch. Afterwards it offers the address change, so the old home
/// address stays in the history. Pops with true when recorded.
class MarriageScreen extends ConsumerWidget {
  const MarriageScreen({required this.devoteeId, super.key});

  final String devoteeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(devoteeDetailProvider(devoteeId));
    return switch (detail) {
      AsyncValue(:final value?) => _MarriageForm(devotee: value),
      _ => Scaffold(
        appBar: AppBar(title: Text(l10n.marriageTitle)),
        body: AsyncView(
          value: detail,
          onRetry: () => ref.invalidate(devoteeDetailProvider(devoteeId)),
          builder: (_) => const SizedBox.shrink(),
        ),
      ),
    };
  }
}

class _MarriageForm extends ConsumerStatefulWidget {
  const _MarriageForm({required this.devotee});

  final DevoteeDetail devotee;

  @override
  ConsumerState<_MarriageForm> createState() => _MarriageFormState();
}

/// One spouse as the form needs them.
typedef _Spouse = ({String id, String name, String gender});

class _MarriageFormState extends ConsumerState<_MarriageForm> {
  _Spouse? _other;
  DateTime? _date;
  bool _brideMoves = true;
  MarriageFamilyMode _mode = MarriageFamilyMode.join;
  String? _familyId;
  final _newName = TextEditingController();
  final _newNameGu = TextEditingController();
  String? _newFamilyBranchId;
  String? _newBranchId;
  bool _busy = false;
  String? _error;

  /// Something has been entered and not saved.
  bool _unsaved = false;

  _Spouse get _me => (
    id: widget.devotee.id,
    name: widget.devotee.fullName,
    gender: widget.devotee.personal.gender ?? '',
  );

  _Spouse? get _bride => _pair()?.bride;
  _Spouse? get _groom => _pair()?.groom;

  ({_Spouse bride, _Spouse groom})? _pair() {
    final o = _other;
    if (o == null || o.gender == _me.gender) return null;
    return _me.gender == 'female'
        ? (bride: _me, groom: o)
        : (bride: o, groom: _me);
  }

  _Spouse? get _mover => _brideMoves ? _bride : _groom;
  _Spouse? get _stayer => _brideMoves ? _groom : _bride;

  @override
  void dispose() {
    _newName.dispose();
    _newNameGu.dispose();
    super.dispose();
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _unsaved = true;
  });

  Future<void> _pickSpouse() async {
    final l10n = AppLocalizations.of(context);
    final picked = await pickDevotee(
      context,
      title: l10n.marriagePickSpouse,
      excludeId: widget.devotee.id,
    );
    if (picked == null || !mounted) return;
    _change(() {
      _other = (id: picked.id, name: picked.fullName, gender: picked.gender);
      _familyId = null;
      _error = picked.gender == _me.gender ? l10n.marriageSameGender : null;
    });
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final pair = _pair();
    if (_other == null) {
      setState(() => _error = l10n.marriageSpouseRequired);
      return;
    }
    if (pair == null) {
      setState(() => _error = l10n.marriageSameGender);
      return;
    }
    if (_mode == MarriageFamilyMode.join && _familyId == null) {
      setState(() => _error = l10n.marriageJoinRequired);
      return;
    }
    if (_mode == MarriageFamilyMode.newFamily) {
      if (_newName.text.trim().isEmpty) {
        setState(() => _error = l10n.familyNameRequired);
        return;
      }
      if (_newFamilyBranchId == null) {
        setState(() => _error = l10n.familyBranchRequired);
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final mover = _mover!;
    try {
      await ref
          .read(familyRepositoryProvider)
          .recordMarriage(
            MarriageRequest(
              brideId: pair.bride.id,
              groomId: pair.groom.id,
              marriageDate: _date,
              brideMoves: _brideMoves,
              familyMode: _mode,
              familyId: _mode == MarriageFamilyMode.join ? _familyId : null,
              newFamilyName: _mode == MarriageFamilyMode.newFamily
                  ? _newName.text.trim()
                  : null,
              newFamilyNameGu:
                  _mode == MarriageFamilyMode.newFamily &&
                      _newNameGu.text.trim().isNotEmpty
                  ? _newNameGu.text.trim()
                  : null,
              newFamilyBranchId: _mode == MarriageFamilyMode.newFamily
                  ? _newFamilyBranchId
                  : null,
              newBranchId: _newBranchId,
            ),
          );
      ref
        ..invalidate(devoteeFamilyProvider)
        ..invalidate(familyDetailProvider)
        ..invalidate(familyListProvider)
        ..invalidate(familyPagesProvider)
        ..invalidate(devoteeDetailProvider);
      if (!mounted) return;
      setState(() {
        _unsaved = false;
        _busy = false;
      });
      showMessage(context, l10n.marriageDone);
      await _offerAddressChange(mover);
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Offers to change the moving spouse's home address from the marriage
  /// date, when they have one the user may change.
  Future<void> _offerAddressChange(_Spouse mover) async {
    final l10n = AppLocalizations.of(context);
    final AddressBook book;
    try {
      book = await ref.read(addressBookProvider((mover.id, false)).future);
    } catch (_) {
      return;
    }
    final home = book.current
        .where((a) => a.type == AddressType.currentResidential)
        .firstOrNull;
    if (!book.canEdit || home == null || !mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.marriageAddressTitle(mover.name)),
        content: Text(l10n.marriageAddressMessage),
        actions: [
          TextButton(
            key: const Key('marriage-address-later'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.marriageAddressLater),
          ),
          FilledButton(
            key: const Key('marriage-address-now'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.marriageAddressNow),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    // The change cannot start before the current address did.
    final today = DateUtils.dateOnly(DateTime.now());
    var from = _date ?? today;
    if (from.isBefore(home.validFrom)) from = home.validFrom;
    final query = Uri(
      queryParameters: {'reason': l10n.marriageReason, 'from': isoDate(from)!},
    ).query;
    await context.push(
      '/devotees/${mover.id}/addresses/${home.id}/change?$query',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final pair = _pair();
    final stayer = _stayer;
    final branches = ref.watch(myBranchesProvider).value ?? const [];
    final stayerFamilies = stayer == null
        ? null
        : ref.watch(devoteeFamilyProvider(stayer.id));
    final joinable = [
      ...?stayerFamilies?.value?.currentFamilies.where((m) => m.inScope),
    ];
    if (_mode == MarriageFamilyMode.join &&
        _familyId == null &&
        joinable.isNotEmpty) {
      final primary =
          joinable.where((m) => m.isPrimary).firstOrNull ?? joinable.first;
      _familyId = primary.familyId;
    }

    return UnsavedGuard(
      unsaved: _unsaved && !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.marriageTitle)),
        bottomNavigationBar: FormActionBar(
          buttonKey: const Key('marriage-save'),
          label: l10n.marriageSave,
          busy: _busy,
          error: _error,
          errorKey: const Key('marriage-error'),
          onPressed: _save,
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.field,
              children: [
                PickerField(
                  key: const Key('marriage-spouse'),
                  label: l10n.marriageSpouse,
                  value: _other?.name,
                  emptyText: l10n.marriagePickSpouse,
                  icon: Icons.person_search_outlined,
                  onTap: _busy ? null : _pickSpouse,
                ),
                if (pair != null) ...[
                  Text(l10n.marriageBride(pair.bride.name)),
                  Text(l10n.marriageGroom(pair.groom.name)),
                ],
                DateField(
                  fieldKey: const Key('marriage-date'),
                  label: l10n.marriageDate,
                  value: _date,
                  emptyText: l10n.marriageDateUnknown,
                  onChanged: (v) => _change(() => _date = v),
                ),
                Text(
                  l10n.marriageWhoMoves,
                  style: AppTheme.sectionStyle(context),
                ),
                RadioGroup<bool>(
                  groupValue: _brideMoves,
                  onChanged: (v) => _change(() {
                    _brideMoves = v ?? true;
                    _familyId = null;
                  }),
                  child: Column(
                    children: [
                      RadioListTile<bool>(
                        key: const Key('marriage-bride-moves'),
                        contentPadding: EdgeInsets.zero,
                        value: true,
                        title: Text(l10n.marriageBrideMoves),
                      ),
                      RadioListTile<bool>(
                        key: const Key('marriage-groom-moves'),
                        contentPadding: EdgeInsets.zero,
                        value: false,
                        title: Text(l10n.marriageGroomMoves),
                      ),
                    ],
                  ),
                ),
                Text(
                  l10n.marriageFamily,
                  style: AppTheme.sectionStyle(context),
                ),
                RadioGroup<MarriageFamilyMode>(
                  groupValue: _mode,
                  onChanged: (v) => _change(() => _mode = v ?? _mode),
                  child: Column(
                    children: [
                      for (final (mode, label) in [
                        (MarriageFamilyMode.join, l10n.marriageJoin),
                        (MarriageFamilyMode.newFamily, l10n.marriageNew),
                        (MarriageFamilyMode.none, l10n.marriageNone),
                      ])
                        RadioListTile<MarriageFamilyMode>(
                          key: Key('marriage-mode-${mode.code}'),
                          contentPadding: EdgeInsets.zero,
                          value: mode,
                          title: Text(label),
                        ),
                    ],
                  ),
                ),
                if (_mode == MarriageFamilyMode.join && stayer != null)
                  if (joinable.isEmpty)
                    Text(
                      stayerFamilies?.isLoading ?? false
                          ? ''
                          : l10n.marriageNoFamilies(stayer.name),
                    )
                  else
                    DropdownButtonFormField<String>(
                      key: const Key('marriage-family'),
                      initialValue: _familyId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: l10n.marriageJoinWhich,
                      ),
                      items: [
                        for (final m in joinable)
                          DropdownMenuItem(
                            value: m.familyId,
                            child: Text('${m.name(lang)} (${m.familyCode})'),
                          ),
                      ],
                      onChanged: (v) => _change(() => _familyId = v),
                    ),
                if (_mode == MarriageFamilyMode.newFamily) ...[
                  TextField(
                    key: const Key('marriage-new-name'),
                    controller: _newName,
                    decoration: InputDecoration(labelText: l10n.familyName),
                  ),
                  TextField(
                    key: const Key('marriage-new-name-gu'),
                    controller: _newNameGu,
                    decoration: InputDecoration(labelText: l10n.familyNameGu),
                  ),
                  DropdownButtonFormField<String>(
                    key: const Key('marriage-new-branch'),
                    initialValue: _newFamilyBranchId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l10n.familyBranch),
                    items: [
                      for (final b in branches)
                        DropdownMenuItem(
                          value: b.id,
                          child: Text(localName(b.name, b.nameGu, lang)),
                        ),
                    ],
                    onChanged: (v) => _change(() => _newFamilyBranchId = v),
                  ),
                ],
                if (_mode != MarriageFamilyMode.none)
                  Text(
                    l10n.marriageKeepsBirthFamily,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                DropdownButtonFormField<String?>(
                  key: const Key('marriage-branch'),
                  initialValue: _newBranchId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.marriageBranch),
                  items: [
                    DropdownMenuItem(child: Text(l10n.marriageSameBranch)),
                    for (final b in branches)
                      DropdownMenuItem(
                        value: b.id,
                        child: Text(localName(b.name, b.nameGu, lang)),
                      ),
                  ],
                  onChanged: (v) => _change(() => _newBranchId = v),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
