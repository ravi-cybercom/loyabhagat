import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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
      _ => Scaffold(
        appBar: AppBar(title: Text(l10n.addressesTitle)),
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

  Future<void> _pickPlace() async {
    final hit = await showGeoPicker(context);
    if (hit == null || !mounted) return;
    final lang = languageOf(context);
    setState(() {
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
    if (point == null) return;
    setState(() {
      _point = point;
      _pinTouched = true;
    });
  }

  void _removePin() => setState(() {
    _point = null;
    _pinTouched = true;
  });

  Future<void> _pickDate({required bool future}) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: future ? (_expectedReturn ?? today) : _from,
      firstDate: future
          ? today
          : (_isChange ? _existing!.validFrom : DateTime(1900)),
      lastDate: future ? DateTime(today.year + 20) : today,
    );
    if (picked == null) return;
    setState(() {
      if (future) {
        _expectedReturn = picked;
      } else {
        _from = picked;
      }
    });
  }

  String? _text(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final type = _type;
    if (type == null) return;
    final formOk = _formKey.currentState!.validate();
    setState(() {
      _placeMissing = _geoId == null;
      _ownershipMissing = type.needsOwnership && _ownership == null;
      _error = null;
    });
    if (!formOk || _placeMissing || _ownershipMissing) return;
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
    final date = DateFormat.yMMMd();
    final type = _type;
    final missingExisting =
        widget.mode != AddressFormMode.add && _existing == null;

    final title = switch (widget.mode) {
      AddressFormMode.add => l10n.addressAddTitle,
      AddressFormMode.change => l10n.addressChangeTitle,
      AddressFormMode.correct => l10n.addressCorrectTitle,
    };

    if (missingExisting || type == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(child: Text(l10n.addressNone)),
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

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          TextButton(
            key: const Key('address-save'),
            onPressed: _busy ? null : _save,
            child: Text(l10n.save),
          ),
        ],
      ),
      // A Column, not a lazy ListView, so fields keep their state when the
      // ownership or living-away rows come and go.
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          key: const Key('address-form-scroll'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _error!,
                    key: const Key('address-form-error'),
                    style: errorStyle,
                  ),
                ),
              if (_isCorrect)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(l10n.addressCorrectNote),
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
                  onChanged: (v) => setState(() => _type = v),
                )
              else
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.addressType),
                  subtitle: Text(addressTypeLabel(l10n, type)),
                ),
              ListTile(
                key: const Key('address-place'),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.addressPlace),
                subtitle: Text(
                  placeName ??
                      (_placeMissing ? l10n.addressPlaceRequired : l10n.notSet),
                  style: _placeMissing ? errorStyle : null,
                ),
                trailing: TextButton(
                  key: const Key('address-pick-place'),
                  onPressed: _pickPlace,
                  child: Text(l10n.addressPickPlace),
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
                decoration: InputDecoration(labelText: l10n.addressLandmark),
              ),
              TextFormField(
                key: const Key('address-postal'),
                controller: _postal,
                keyboardType: TextInputType.visiblePassword,
                decoration: InputDecoration(labelText: l10n.addressPostalCode),
                validator: (v) =>
                    (v ?? '').trim().isEmpty || isValidPostalCode(v!)
                    ? null
                    : l10n.addressPostalCodeInvalid,
              ),
              if (type.hasOwnership) ...[
                const SizedBox(height: 16),
                Text(l10n.addressOwnership, style: theme.textTheme.bodySmall),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final o in HouseOwnership.values)
                      ChoiceChip(
                        key: Key('address-ownership-${o.code}'),
                        label: Text(ownershipLabel(l10n, o)),
                        selected: _ownership == o,
                        onSelected: (_) => setState(() {
                          _ownership = o;
                          _ownershipMissing = false;
                        }),
                      ),
                  ],
                ),
                if (_ownershipMissing)
                  Text(l10n.addressOwnershipRequired, style: errorStyle),
              ],
              const SizedBox(height: 8),
              ListTile(
                key: const Key('address-pin'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  hasPin ? Icons.location_on : Icons.location_off_outlined,
                ),
                title: Text(l10n.addressMapPin),
                subtitle: Text(
                  _isCorrect && _pinTouched && _point == null
                      ? l10n.addressPinRemoved
                      : hasPin
                      ? l10n.addressPinSet
                      : l10n.addressNotPinned,
                ),
                trailing: Wrap(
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
                        hasPin ? l10n.addressPinMove : l10n.addressSetPin,
                      ),
                    ),
                  ],
                ),
              ),
              if (type.hasStayDetails) ...[
                const SizedBox(height: 8),
                Text(l10n.addressLivingAway, style: theme.textTheme.titleSmall),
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
                  onChanged: (v) => setState(() => _stayReason = v),
                ),
                TextFormField(
                  key: const Key('address-employment'),
                  controller: _employment,
                  decoration: InputDecoration(
                    labelText: l10n.addressEmploymentLocation,
                  ),
                ),
                ListTile(
                  key: const Key('address-expected-return'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.addressExpectedReturn),
                  subtitle: Text(
                    _expectedReturn == null
                        ? l10n.notSet
                        : date.format(_expectedReturn!),
                  ),
                  trailing: Wrap(
                    children: [
                      if (_expectedReturn != null)
                        IconButton(
                          tooltip: l10n.clear,
                          icon: const Icon(Icons.close),
                          onPressed: () =>
                              setState(() => _expectedReturn = null),
                        ),
                      IconButton(
                        icon: const Icon(Icons.event_outlined),
                        onPressed: () => _pickDate(future: true),
                      ),
                    ],
                  ),
                ),
              ],
              if (!_isCorrect)
                ListTile(
                  key: const Key('address-from'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _isChange ? l10n.addressMovedOn : l10n.addressFrom,
                  ),
                  subtitle: Text(date.format(_from)),
                  trailing: IconButton(
                    icon: const Icon(Icons.event_outlined),
                    onPressed: () => _pickDate(future: false),
                  ),
                ),
              if (_isChange)
                TextField(
                  key: const Key('address-reason'),
                  controller: _reason,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: l10n.reason,
                    hintText: l10n.addressChangeReasonHint,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
