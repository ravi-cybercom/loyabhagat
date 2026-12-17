import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/address/address_models.dart';
import '../../core/address/address_providers.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../core/map/map_point.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../devotees/devotee_dialogs.dart';
import '../geography/geo_widgets.dart';
import '../map/location_picker_screen.dart';
import 'address_labels.dart';

/// The Addresses part of a devotee's profile (ADDR-01): current addresses,
/// the "living away" flags and, on request, earlier addresses.
class AddressesSection extends ConsumerStatefulWidget {
  const AddressesSection({
    required this.devoteeId,
    this.readOnly = false,
    super.key,
  });

  final String devoteeId;

  /// True for an archived devotee: addresses are shown but not changed.
  final bool readOnly;

  @override
  ConsumerState<AddressesSection> createState() => _AddressesSectionState();
}

class _AddressesSectionState extends ConsumerState<AddressesSection> {
  bool _history = false;

  (String, bool) get _key => (widget.devoteeId, _history);

  void _reload() => ref.invalidate(addressBookProvider(_key));

  String get _base => '/devotees/${widget.devoteeId}/addresses';

  Future<void> _push(String path) async {
    final saved = await context.push<bool>(path);
    if (saved == true && mounted) _reload();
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

  Future<void> _setPin(Address a) async {
    final point = await Navigator.of(context).push<MapPoint>(
      MaterialPageRoute(
        builder: (_) =>
            LocationPickerScreen(initial: a.point, geoUnitId: a.geoUnitId),
      ),
    );
    if (point == null || !mounted) return;
    await _run(
      () => ref
          .read(addressRepositoryProvider)
          .correct(
            a.id,
            AddressDraft.fromAddress(a, point: point, sendPoint: true),
          ),
      AppLocalizations.of(context).saved,
    );
  }

  Future<void> _end(Address a) async {
    final l10n = AppLocalizations.of(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(
        title: l10n.addressEndTitle,
        message: l10n.addressEndMessage,
        action: l10n.addressEnd,
      ),
    );
    if (reason == null || !mounted) return;
    await _run(
      () => ref.read(addressRepositoryProvider).end(a.id, reason: reason),
      l10n.addressEnded,
    );
  }

  Future<void> _verify(Address a, VerificationStatus status) => _run(
    () => ref.read(addressRepositoryProvider).verify(a.id, status),
    AppLocalizations.of(context).saved,
  );

  void _onAction(Address a, String action) {
    switch (action) {
      case 'change':
        _push('$_base/${a.id}/change');
      case 'correct':
        _push('$_base/${a.id}/edit');
      case 'pin':
        _setPin(a);
      case 'end':
        _end(a);
      case 'verified':
        _verify(a, VerificationStatus.verified);
      case 'needs_correction':
        _verify(a, VerificationStatus.needsCorrection);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final book = ref.watch(addressBookProvider(_key));
    final b = book.value;
    final canEdit = (b?.canEdit ?? false) && !widget.readOnly;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.addressesTitle,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: Theme.of(context).colorScheme.primary),
                ),
              ),
              if (canEdit && b!.addableTypes.isNotEmpty)
                TextButton.icon(
                  key: const Key('address-add'),
                  onPressed: () => _push('$_base/new'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.addressAdd),
                ),
            ],
          ),
        ),
        switch (book) {
          AsyncValue(:final value?) => _List(
            book: value,
            history: _history,
            canEdit: canEdit,
            onAction: _onAction,
          ),
          AsyncValue(:final error?) => ListTile(
            title: Text('$error'),
            trailing: TextButton(onPressed: _reload, child: Text(l10n.retry)),
          ),
          _ => const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
        },
        SwitchListTile(
          key: const Key('address-history'),
          dense: true,
          value: _history,
          title: Text(l10n.addressShowHistory),
          onChanged: (v) => setState(() => _history = v),
        ),
      ],
    );
  }
}

class _List extends StatelessWidget {
  const _List({
    required this.book,
    required this.history,
    required this.canEdit,
    required this.onAction,
  });

  final AddressBook book;
  final bool history;
  final bool canEdit;
  final void Function(Address, String) onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final current = book.current.toList();
    final earlier = book.addresses.where((a) => !a.isCurrent).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (book.outsideHomeCity == true || book.outsideBranchArea == true)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                if (book.outsideHomeCity == true)
                  Chip(
                    key: const Key('address-outside-home-city'),
                    avatar: const Icon(Icons.flight_takeoff, size: 18),
                    label: Text(l10n.addressOutsideHomeCity),
                  ),
                if (book.outsideBranchArea == true)
                  Chip(
                    key: const Key('address-outside-branch-area'),
                    avatar: const Icon(Icons.wrong_location_outlined, size: 18),
                    label: Text(l10n.addressOutsideBranchArea),
                  ),
              ],
            ),
          ),
        if (current.isEmpty)
          ListTile(dense: true, title: Text(l10n.addressNone)),
        for (final a in current)
          _AddressTile(
            address: a,
            canEdit: canEdit,
            onAction: (action) => onAction(a, action),
          ),
        if (history)
          for (final a in earlier) _AddressTile(address: a, canEdit: false),
      ],
    );
  }
}

class _AddressTile extends StatelessWidget {
  const _AddressTile({
    required this.address,
    required this.canEdit,
    this.onAction,
  });

  final Address address;
  final bool canEdit;
  final void Function(String)? onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final date = DateFormat.yMMMd();
    final a = address;
    final theme = Theme.of(context);

    final lines = <String>[
      if (a.fullAddress != null) a.fullAddress!,
      [
        localName(a.place, a.placeGu, lang),
        if (a.postalCode != null) a.postalCode!,
      ].join(' '),
      if (a.landmark != null) '${l10n.addressLandmark}: ${a.landmark}',
      [
        if (a.ownership != null) ownershipLabel(l10n, a.ownership!),
        if (a.stayReason != null) stayReasonLabel(l10n, a.stayReason!),
        if (a.employmentLocation != null) a.employmentLocation!,
        if (a.isCurrent && a.expectedReturn != null)
          l10n.addressExpectedBack(date.format(a.expectedReturn!)),
        if (a.actualReturn != null)
          l10n.addressReturned(date.format(a.actualReturn!)),
      ].join(' · '),
      a.isCurrent
          ? l10n.devoteeSince(date.format(a.validFrom))
          : [
              l10n.devoteeFromTo(
                date.format(a.validFrom),
                date.format(a.validTo!),
              ),
              if (a.changeReason != null) a.changeReason!,
            ].join(' · '),
    ].where((l) => l.isNotEmpty).toList();

    return ListTile(
      key: Key('address-${a.id}'),
      isThreeLine: true,
      enabled: a.isCurrent,
      leading: Icon(switch (a.type) {
        AddressType.currentResidential => Icons.home_outlined,
        AddressType.permanent => Icons.cottage_outlined,
        AddressType.temporary => Icons.hotel_outlined,
        AddressType.business => Icons.storefront_outlined,
      }),
      title: Text(addressTypeLabel(l10n, a.type)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in lines) Text(l),
          if (a.isCurrent)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _Badge(
                    key: Key('address-${a.id}-pin'),
                    icon: a.hasLocation
                        ? Icons.location_on
                        : Icons.location_off_outlined,
                    text: a.hasLocation
                        ? l10n.addressPinned
                        : l10n.addressNotPinned,
                  ),
                  _Badge(
                    icon: switch (a.verification) {
                      VerificationStatus.verified => Icons.verified_outlined,
                      VerificationStatus.unverified => Icons.help_outline,
                      VerificationStatus.needsCorrection =>
                        Icons.report_outlined,
                    },
                    text: verificationLabel(l10n, a.verification),
                    color: a.verification == VerificationStatus.needsCorrection
                        ? theme.colorScheme.error
                        : null,
                  ),
                  if (a.point != null)
                    ActionChip(
                      key: Key('address-${a.id}-open-map'),
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.map_outlined, size: 16),
                      label: Text(l10n.addressOpenMap),
                      onPressed: () => launchUrl(
                        a.point!.osmUri,
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
      trailing: canEdit && a.isCurrent && onAction != null
          ? PopupMenuButton<String>(
              key: Key('address-${a.id}-menu'),
              onSelected: onAction,
              itemBuilder: (_) => [
                if (a.type.isSingle)
                  PopupMenuItem(
                    key: const Key('address-change'),
                    value: 'change',
                    child: Text(l10n.addressChange),
                  ),
                PopupMenuItem(
                  key: const Key('address-correct'),
                  value: 'correct',
                  child: Text(l10n.addressCorrect),
                ),
                PopupMenuItem(
                  key: const Key('address-pin'),
                  value: 'pin',
                  child: Text(
                    a.hasLocation ? l10n.addressPinMove : l10n.addressSetPin,
                  ),
                ),
                if (a.type.canEnd)
                  PopupMenuItem(
                    key: const Key('address-end'),
                    value: 'end',
                    child: Text(l10n.addressEnd),
                  ),
                if (a.verification != VerificationStatus.verified)
                  PopupMenuItem(
                    key: const Key('address-verify'),
                    value: 'verified',
                    child: Text(l10n.addressMarkVerified),
                  ),
                if (a.verification != VerificationStatus.needsCorrection)
                  PopupMenuItem(
                    key: const Key('address-needs-correction'),
                    value: 'needs_correction',
                    child: Text(l10n.addressMarkNeedsCorrection),
                  ),
              ],
            )
          : null,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.text, this.color, super.key});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: color);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 2),
        Text(text, style: style),
      ],
    );
  }
}
