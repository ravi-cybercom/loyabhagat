import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/address/address_models.dart';
import '../../core/address/address_providers.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../core/map/map_point.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart';
import '../map/location_picker_screen.dart';
import 'address_labels.dart';
import '../../shared/ui.dart';
import '../../shared/layout.dart';

enum AddressFormMode { add, change, correct }

/// ADDR-02: add an address, record a move (the old address goes into the
/// history), or correct a mistake in place.
class AddressFormScreen extends ConsumerWidget {
  const AddressFormScreen({
    required this.devoteeId,
    required this.mode,
    this.addressId,
    this.initialReason,
    this.initialFrom,
    super.key,
  });

  final String devoteeId;
  final AddressFormMode mode;
  final String? addressId;

  /// Filled in when another step (a marriage, say) opens the form.
  final String? initialReason;
  final DateTime? initialFrom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final key = (devoteeId, false);
    final book = ref.watch(addressBookProvider(key));
    return switch (book) {
      AsyncValue(:final value?) => _Form(
        devoteeId: devoteeId,
        mode: mode,
        book: value,
        existing: addressId == null ? null : value.byId(addressId!),
        initialReason: initialReason,
        initialFrom: initialFrom,
      ),
      _ => PageScaffold(
        title: l10n.addressesTitle,
        body: AsyncView(
          value: book,
          onRetry: () => ref.invalidate(addressBookProvider(key)),
          builder: (_) => const SizedBox.shrink(),
        ),
      ),
    };
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({
    required this.devoteeId,
    required this.mode,
    required this.book,
    this.existing,
    this.initialReason,
    this.initialFrom,
  });

  final String devoteeId;
  final AddressFormMode mode;
  final AddressBook book;
  final Address? existing;
  final String? initialReason;
  final DateTime? initialFrom;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  final _formKey = GlobalKey<FormState>();

  /// Kept from when the form opened: after a move the profile reloads and
  /// the old address is no longer current.
  late final Address? _existing = widget.existing;
  late final _full = TextEditingController(text: _start?.fullAddress);
  late final _landmark = TextEditingController(text: _start?.landmark);
  late final _postal = TextEditingController(text: _start?.postalCode);
  late final _employment = TextEditingController(
    text: _start?.employmentLocation,
  );
  late final _reason = TextEditingController(text: widget.initialReason);

  late AddressType? _type;

  /// The types offered when the form opened. Kept, because the list on the
  /// profile can reload (and lose the type just added) while this closes.
  late final List<AddressType> _types = widget.book.addableTypes;
  HouseOwnership? _ownership;
  String? _geoId;

  /// The name of a place picked here; the saved place is named in build.
  String? _pickedName;
  StayReason? _stayReason;
  DateTime? _expectedReturn;
  late DateTime _from =
      widget.initialFrom ?? DateUtils.dateOnly(DateTime.now());

  /// The point to save. For a correction, only sent when [_pinTouched].
  MapPoint? _point;
  bool _pinTouched = false;

  bool _busy = false;
  String? _error;
  bool _placeMissing = false;
  bool _ownershipMissing = false;
  final _placeField = GlobalKey();
  final _ownershipField = GlobalKey();

  /// Something has been changed and not saved.
  bool _unsaved = false;

  bool get _isCorrect => widget.mode == AddressFormMode.correct;
  bool get _isChange => widget.mode == AddressFormMode.change;

  /// What the fields start from: the address for a correction; for a move,
  /// only its type, place and ownership, since the rest is new.
  Address? get _start => _isCorrect ? _existing : null;

  @override
  void initState() {
    super.initState();
    final e = _existing;
    if (widget.mode == AddressFormMode.add) {
      _type = _types.isEmpty ? null : _types.first;
    } else if (e != null) {
      _type = e.type;
      _ownership = e.ownership;
      _geoId = e.geoUnitId;
      if (_isCorrect) {
        _stayReason = e.stayReason;
        _expectedReturn = e.expectedReturn;
        _point = e.point;
      }
    }
  }

  @override
  void dispose() {
    for (final c in [_full, _landmark, _postal, _employment, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _unsaved = true;
  });

  Future<void> _pickPlace() async {
    final hit = await showGeoPicker(context);
    if (hit == null || !mounted) return;
    final lang = languageOf(context);
    _change(() {
      _geoId = hit.id;
      _pickedName = localName(hit.fullName, hit.fullNameGu, lang);
      _placeMissing = false;
    });
  }

  Future<void> _pickPin() async {
    final point = await Navigator.of(context).push<MapPoint>(
      MaterialPageRoute(
        builder: (_) =>
            LocationPickerScreen(initial: _point, geoUnitId: _geoId),
      ),
    );
    if (point == null || !mounted) return;
    _change(() {
      _point = point;
      _pinTouched = true;
    });
  }

  void _removePin() => _change(() {
    _point = null;
    _pinTouched = true;
  });

  String? _text(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final type = _type;
    if (type == null) return;
    final invalid = _formKey.currentState!.validateGranularly();
    setState(() {
      _placeMissing = _geoId == null;
      _ownershipMissing = type.needsOwnership && _ownership == null;
      _error = null;
    });
    if (invalid.isNotEmpty || _placeMissing || _ownershipMissing) {
      setState(() => _error = l10n.devoteeFixErrors);
      if (_placeMissing) {
        showField(_placeField.currentContext!);
      } else if (invalid.isNotEmpty) {
        showFirstInvalid(invalid);
      } else {
        showField(_ownershipField.currentContext!);
      }
      return;
    }
    if (_isChange && _reason.text.trim().isEmpty) {
      setState(() => _error = l10n.reasonRequired);
      return;
    }

    final draft = AddressDraft(
      type: type,
      geoUnitId: _geoId,
      ownership: type.hasOwnership ? _ownership : null,
      landmark: _text(_landmark),
      fullAddress: _text(_full),
      postalCode: _text(_postal),
      point: _point,
      sendPoint: !_isCorrect || _pinTouched,
      stayReason: type.hasStayDetails ? _stayReason : null,
      employmentLocation: type.hasStayDetails ? _text(_employment) : null,
      expectedReturn: type.hasStayDetails ? _expectedReturn : null,
      validFrom: widget.mode == AddressFormMode.add ? _from : null,
    );

    setState(() => _busy = true);
    final repo = ref.read(addressRepositoryProvider);
    try {
      switch (widget.mode) {
        case AddressFormMode.add:
          await repo.add(widget.devoteeId, draft);
        case AddressFormMode.change:
          await repo.change(
            _existing!.id,
            draft,
            reason: _reason.text.trim(),
            from: _from,
          );
        case AddressFormMode.correct:
          await repo.correct(_existing!.id, draft);
      }
      if (!mounted) return;
      _unsaved = false;
      showMessage(context, l10n.saved);
      context.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final type = _type;
    final missingExisting =
        widget.mode != AddressFormMode.add && _existing == null;

    final title = switch (widget.mode) {
      AddressFormMode.add => l10n.addressAddTitle,
      AddressFormMode.change => l10n.addressChangeTitle,
      AddressFormMode.correct => l10n.addressCorrectTitle,
    };

    if (missingExisting || type == null) {
      return PageScaffold(
        title: title,
        body: EmptyState(icon: Icons.home_outlined, text: l10n.addressNone),
      );
    }

    final hasPin = _isCorrect && !_pinTouched
        ? _existing!.hasLocation
        : _point != null;
    final errorStyle = TextStyle(color: theme.colorScheme.error);
    final e = _existing;
    final placeName =
        _pickedName ??
        (e != null && _geoId == e.geoUnitId
            ? localName(e.place, e.placeGu, languageOf(context))
            : null);

    return UnsavedGuard(
      unsaved: _unsaved && !_busy,
      child: PageScaffold(
        title: title,
        maxWidth: PageSize.form,
        bottomBar: FormActionBar(
          buttonKey: const Key('address-save'),
          label: l10n.save,
          busy: _busy,
          error: _error,
          errorKey: const Key('address-form-error'),
          onPressed: _save,
        ),
        // A Column, not a lazy ListView, so fields keep their state when the
        // ownership or living-away rows come and go.
        body: Form(
          key: _formKey,
          onChanged: () {
            if (!_unsaved) setState(() => _unsaved = true);
          },
          child: SingleChildScrollView(
            key: const Key('address-form-scroll'),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: FormGroups(
              groups: [
                FormGroup(null, [
                  if (_isCorrect)
                    FullWidth(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(l10n.addressCorrectNote),
                        ),
                      ),
                    ),
                  if (widget.mode == AddressFormMode.add)
                    DropdownButtonFormField<AddressType>(
                      key: const Key('address-type'),
                      initialValue: type,
                      decoration: InputDecoration(labelText: l10n.addressType),
                      items: [
                        for (final t in _types)
                          DropdownMenuItem(
                            value: t,
                            child: Text(addressTypeLabel(l10n, t)),
                          ),
                      ],
                      onChanged: (v) => _change(() => _type = v),
                    )
                  else
                    InputDecorator(
                      decoration: InputDecoration(
                        labelText: l10n.addressType,
                        enabled: false,
                      ),
                      child: Text(addressTypeLabel(l10n, type)),
                    ),
                  FullWidth(
                    key: _placeField,
                    child: PickerField(
                      key: const Key('address-pick-place'),
                      label: l10n.addressPlace,
                      value: placeName,
                      emptyText: l10n.addressPickPlace,
                      icon: Icons.search,
                      errorText: _placeMissing
                          ? l10n.addressPlaceRequired
                          : null,
                      onTap: _pickPlace,
                    ),
                  ),
                  TextFormField(
                    key: const Key('address-full'),
                    controller: _full,
                    maxLines: 3,
                    minLines: 1,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: l10n.addressFull),
                  ),
                  TextFormField(
                    key: const Key('address-landmark'),
                    controller: _landmark,
                    decoration: InputDecoration(
                      labelText: l10n.addressLandmark,
                    ),
                  ),
                  TextFormField(
                    key: const Key('address-postal'),
                    controller: _postal,
                    keyboardType: TextInputType.visiblePassword,
                    decoration: InputDecoration(
                      labelText: l10n.addressPostalCode,
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty || isValidPostalCode(v!)
                        ? null
                        : l10n.addressPostalCodeInvalid,
                  ),
                  if (type.hasOwnership) ...[
                    Text(
                      l10n.addressOwnership,
                      key: _ownershipField,
                      style: theme.textTheme.bodySmall,
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final o in HouseOwnership.values)
                          ChoiceChip(
                            key: Key('address-ownership-${o.code}'),
                            label: Text(ownershipLabel(l10n, o)),
                            selected: _ownership == o,
                            onSelected: (_) => _change(() {
                              _ownership = o;
                              _ownershipMissing = false;
                            }),
                          ),
                      ],
                    ),
                    if (_ownershipMissing)
                      Text(l10n.addressOwnershipRequired, style: errorStyle),
                  ],
                  FullWidth(
                    child: Card(
                      child: ActionTile(
                        key: const Key('address-pin'),
                        leading: Icon(
                          hasPin
                              ? Icons.location_on
                              : Icons.location_off_outlined,
                        ),
                        title: Text(l10n.addressMapPin),
                        subtitle: Text(
                          _isCorrect && _pinTouched && _point == null
                              ? l10n.addressPinRemoved
                              : hasPin
                              ? l10n.addressPinSet
                              : l10n.addressNotPinned,
                        ),
                        action: Wrap(
                          children: [
                            if (hasPin)
                              IconButton(
                                key: const Key('address-pin-remove'),
                                tooltip: l10n.addressPinRemove,
                                icon: const Icon(Icons.close),
                                onPressed: _removePin,
                              ),
                            TextButton(
                              key: const Key('address-pick-pin'),
                              onPressed: _pickPin,
                              child: Text(
                                hasPin
                                    ? l10n.addressPinMove
                                    : l10n.addressSetPin,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ]),
                if (type.hasStayDetails)
                  FormGroup(l10n.addressLivingAway, [
                    DropdownButtonFormField<StayReason>(
                      key: const Key('address-stay-reason'),
                      initialValue: _stayReason,
                      decoration: InputDecoration(
                        labelText: l10n.addressStayReason,
                      ),
                      items: [
                        DropdownMenuItem(child: Text(l10n.notSet)),
                        for (final r in StayReason.values)
                          DropdownMenuItem(
                            value: r,
                            child: Text(stayReasonLabel(l10n, r)),
                          ),
                      ],
                      onChanged: (v) => _change(() => _stayReason = v),
                    ),
                    TextFormField(
                      key: const Key('address-employment'),
                      controller: _employment,
                      decoration: InputDecoration(
                        labelText: l10n.addressEmploymentLocation,
                      ),
                    ),
                    DateField(
                      fieldKey: const Key('address-expected-return'),
                      label: l10n.addressExpectedReturn,
                      value: _expectedReturn,
                      emptyText: l10n.notSet,
                      firstDate: DateUtils.dateOnly(DateTime.now()),
                      lastDate: DateTime(DateTime.now().year + 20),
                      initialDate: DateUtils.dateOnly(DateTime.now()),
                      onChanged: (v) => _change(() => _expectedReturn = v),
                    ),
                  ]),
                if (!_isCorrect)
                  FormGroup(null, [
                    DateField(
                      fieldKey: const Key('address-from'),
                      label: _isChange ? l10n.addressMovedOn : l10n.addressFrom,
                      value: _from,
                      emptyText: l10n.notSet,
                      canClear: false,
                      firstDate: _isChange ? _existing!.validFrom : null,
                      onChanged: (v) => _change(() => _from = v ?? _from),
                    ),
                    if (_isChange)
                      TextFormField(
                        key: const Key('address-reason'),
                        controller: _reason,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: l10n.reason,
                          hintText: l10n.addressChangeReasonHint,
                        ),
                      ),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
