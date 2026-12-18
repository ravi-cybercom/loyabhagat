import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/address/address_models.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/devotee/devotee_search.dart';
import '../../core/geo/geo_models.dart';
import '../../core/lifecycle/lifecycle_models.dart';
import '../../core/lookups/lookups_models.dart';
import '../../core/lookups/lookups_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../addresses/address_labels.dart';
import '../geography/geo_widgets.dart';
import '../lifecycle/lifecycle_labels.dart';

/// Opens the filter screen (DEV-02) and returns the chosen filters, or null
/// when the user backs out.
Future<DevoteeFilters?> showDevoteeFilters(
  BuildContext context,
  DevoteeFilters start, {
  bool forMap = false,
}) => Navigator.of(context).push<DevoteeFilters>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => DevoteeFilterScreen(start: start, forMap: forMap),
  ),
);

/// DEV-02: every filter the devotee list can combine. The text search and
/// the deceased and archived switches also show here, so one screen holds the
/// whole search.
class DevoteeFilterScreen extends ConsumerStatefulWidget {
  const DevoteeFilterScreen({
    required this.start,
    this.forMap = false,
    super.key,
  });

  final DevoteeFilters start;

  /// MAP-02: on the map the address types choose which pins to draw, so they
  /// show without a place.
  final bool forMap;

  @override
  ConsumerState<DevoteeFilterScreen> createState() =>
      _DevoteeFilterScreenState();
}

class _DevoteeFilterScreenState extends ConsumerState<DevoteeFilterScreen> {
  late DevoteeFilters _f = widget.start;
  late final _ageMin = TextEditingController(
    text: widget.start.ageMin?.toString() ?? '',
  );
  late final _ageMax = TextEditingController(
    text: widget.start.ageMax?.toString() ?? '',
  );
  String? _ageError;

  @override
  void dispose() {
    _ageMin.dispose();
    _ageMax.dispose();
    super.dispose();
  }

  Set<String> _toggle(Set<String> s, String v, bool on) =>
      on ? {...s, v} : ({...s}..remove(v));

  int? _age(TextEditingController c) {
    final t = c.text.trim();
    if (t.isEmpty) return null;
    final n = int.tryParse(t);
    if (n == null || n < 0 || n > 150) throw const FormatException();
    return n;
  }

  void _apply() {
    final l10n = AppLocalizations.of(context);
    int? min;
    int? max;
    try {
      min = _age(_ageMin);
      max = _age(_ageMax);
    } on FormatException {
      setState(() => _ageError = l10n.searchAgeNumber);
      return;
    }
    if (min != null && max != null && min > max) {
      setState(() => _ageError = l10n.searchAgeInvalid);
      return;
    }
    Navigator.of(context).pop(_f.copyWith(ageMin: min, ageMax: max));
  }

  void _clear() {
    _ageMin.clear();
    _ageMax.clear();
    setState(() {
      _ageError = null;
      _f = DevoteeFilters(query: _f.query);
    });
  }

  Future<void> _pickPlace() async {
    final l10n = AppLocalizations.of(context);
    final gu = languageOf(context) == 'gu';
    final hit = await showGeoPicker(context, title: l10n.searchPlacePick);
    if (hit == null || !mounted) return;
    setState(
      () => _f = _f.copyWith(
        placeId: hit.id,
        placeName: gu && (hit.fullNameGu?.isNotEmpty ?? false)
            ? hit.fullNameGu
            : hit.fullName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final permissions = ref.watch(permissionsProvider);
    final canArchive = permissions.has(Permission.devoteeArchive);
    final canCategories = permissions.has(Permission.categoryRead);
    final canAssociation = permissions.has(Permission.associationRead);
    final branches = ref.watch(myBranchesProvider).value ?? const [];
    final languages = ref.watch(languagesProvider).value ?? const [];
    final sants = ref.watch(santsProvider(false)).value ?? const [];
    final sevas = ref.watch(sevaTypesProvider(false)).value ?? const [];
    final categories = canCategories
        ? ref.watch(categoriesProvider(false)).value ?? const <Category>[]
        : const <Category>[];
    final looked = _f.addressTypes.isEmpty
        ? const {'current_residential', 'temporary'}
        : _f.addressTypes;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(text, style: Theme.of(context).textTheme.labelLarge),
    );
    Widget chips(List<Widget> children) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(spacing: 8, runSpacing: 4, children: children),
    );

    Widget addressChips() => chips([
      for (final code in addressTypeCodes)
        FilterChip(
          key: Key('filter-addr-$code'),
          label: Text(addressTypeLabel(l10n, AddressType.fromCode(code))),
          selected: looked.contains(code),
          onSelected: (on) {
            final next = _toggle(looked, code, on);
            if (next.isEmpty) return;
            setState(() => _f = _f.copyWith(addressTypes: next));
          },
        ),
    ]);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.searchFiltersTitle),
        actions: [
          TextButton(
            key: const Key('filter-clear'),
            onPressed: _clear,
            child: Text(l10n.searchClear),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            key: const Key('filter-apply'),
            onPressed: _apply,
            child: Text(l10n.searchApply),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (widget.forMap) ...[heading(l10n.mapWhichPins), addressChips()],
          heading(l10n.searchLife),
          chips([
            for (final v in LifeFilter.values)
              ChoiceChip(
                key: Key('filter-life-${v.code}'),
                label: Text(switch (v) {
                  LifeFilter.alive => l10n.searchLifeAlive,
                  LifeFilter.deceased => l10n.searchLifeDeceased,
                  LifeFilter.any => l10n.searchLifeAny,
                }),
                selected: _f.life == v,
                onSelected: (_) => setState(() => _f = _f.copyWith(life: v)),
              ),
          ]),
          if (canArchive)
            SwitchListTile(
              key: const Key('filter-archived'),
              title: Text(l10n.devoteesShowArchived),
              value: _f.archived,
              onChanged: (v) => setState(() => _f = _f.copyWith(archived: v)),
            ),
          heading(l10n.searchPerson),
          label(l10n.devoteeGender),
          chips([
            for (final (code, text) in [
              (null, l10n.searchAny),
              ('male', l10n.genderMale),
              ('female', l10n.genderFemale),
            ])
              ChoiceChip(
                key: Key('filter-gender-${code ?? 'any'}'),
                label: Text(text),
                selected: _f.gender == code,
                onSelected: (_) =>
                    setState(() => _f = _f.copyWith(gender: code)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('filter-age-min'),
                    controller: _ageMin,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l10n.searchAgeMin,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() => _ageError = null),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('filter-age-max'),
                    controller: _ageMax,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l10n.searchAgeMax,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() => _ageError = null),
                  ),
                ),
              ],
            ),
          ),
          if (_ageError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                _ageError!,
                key: const Key('filter-age-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          label(l10n.devoteeBloodGroup),
          chips([
            for (final b in bloodGroupCodes)
              FilterChip(
                key: Key('filter-blood-$b'),
                label: Text(b),
                selected: _f.bloodGroups.contains(b),
                onSelected: (on) => setState(
                  () => _f = _f.copyWith(
                    bloodGroups: _toggle(_f.bloodGroups, b, on),
                  ),
                ),
              ),
          ]),
          heading(l10n.searchPlaceSection),
          if (branches.isNotEmpty) ...[
            label(l10n.searchBranches),
            chips([
              for (final b in branches)
                FilterChip(
                  key: Key('filter-branch-${b.id}'),
                  label: Text(localName(b.name, b.nameGu, lang)),
                  selected: _f.branchIds.contains(b.id),
                  onSelected: (on) => setState(
                    () => _f = _f.copyWith(
                      branchIds: _toggle(_f.branchIds, b.id, on),
                    ),
                  ),
                ),
            ]),
          ],
          ListTile(
            key: const Key('filter-place'),
            leading: const Icon(Icons.place_outlined),
            title: Text(l10n.searchPlace),
            subtitle: Text(_f.placeName ?? l10n.searchPlacePick),
            trailing: _f.placeId == null
                ? const Icon(Icons.chevron_right)
                : IconButton(
                    key: const Key('filter-place-clear'),
                    icon: const Icon(Icons.close),
                    tooltip: l10n.clear,
                    onPressed: () => setState(
                      () => _f = _f.copyWith(
                        placeId: null,
                        placeName: null,
                        addressTypes: widget.forMap
                            ? _f.addressTypes
                            : const {},
                      ),
                    ),
                  ),
            onTap: _pickPlace,
          ),
          if (_f.placeId != null && !widget.forMap) ...[
            label(l10n.searchPlaceAddresses),
            addressChips(),
          ],
          label(l10n.searchAway),
          chips([
            for (final (value, text) in [
              (null, l10n.searchAny),
              (true, l10n.searchAwayYes),
              (false, l10n.searchAwayNo),
            ])
              ChoiceChip(
                key: Key('filter-away-${value ?? 'any'}'),
                label: Text(text),
                selected: _f.livingAway == value,
                onSelected: (_) =>
                    setState(() => _f = _f.copyWith(livingAway: value)),
              ),
          ]),
          if (!widget.forMap) ...[
            label(l10n.searchOutsideHomeCity),
            chips([
              for (final (value, text) in [
                (null, l10n.searchAny),
                (true, l10n.searchOutsideYes),
                (false, l10n.searchOutsideNo),
              ])
                ChoiceChip(
                  key: Key('filter-outside-${value ?? 'any'}'),
                  label: Text(text),
                  selected: _f.outsideHomeCity == value,
                  onSelected: (_) =>
                      setState(() => _f = _f.copyWith(outsideHomeCity: value)),
                ),
            ]),
            label(l10n.searchOwnership),
            chips([
              for (final code in ownershipCodes)
                FilterChip(
                  key: Key('filter-ownership-$code'),
                  label: Text(
                    ownershipLabel(l10n, HouseOwnership.fromCode(code)!),
                  ),
                  selected: _f.ownership.contains(code),
                  onSelected: (on) => setState(
                    () => _f = _f.copyWith(
                      ownership: _toggle(_f.ownership, code, on),
                    ),
                  ),
                ),
            ]),
          ],
          heading(l10n.searchMore),
          if (languages.isNotEmpty) ...[
            label(l10n.searchLanguages),
            chips([
              for (final x in languages)
                FilterChip(
                  key: Key('filter-language-${x.code}'),
                  label: Text(localName(x.name, x.nameGu, lang)),
                  selected: _f.languages.contains(x.code),
                  onSelected: (on) => setState(
                    () => _f = _f.copyWith(
                      languages: _toggle(_f.languages, x.code, on),
                    ),
                  ),
                ),
            ]),
          ],
          if (sants.isNotEmpty) ...[
            label(l10n.searchSants),
            chips([
              for (final s in sants)
                FilterChip(
                  key: Key('filter-sant-${s.id}'),
                  label: Text(
                    [
                      if (s.title?.isNotEmpty ?? false) s.title!,
                      localName(s.name, s.nameGu, lang),
                    ].join(' '),
                  ),
                  selected: _f.santIds.contains(s.id),
                  onSelected: (on) => setState(
                    () => _f = _f.copyWith(
                      santIds: _toggle(_f.santIds, s.id, on),
                    ),
                  ),
                ),
            ]),
          ],
          if (sevas.isNotEmpty) ...[
            label(l10n.searchSevas),
            chips([
              for (final s in sevas)
                FilterChip(
                  key: Key('filter-seva-${s.id}'),
                  label: Text(localName(s.name, s.nameGu, lang)),
                  selected: _f.sevaTypeIds.contains(s.id),
                  onSelected: (on) => setState(
                    () => _f = _f.copyWith(
                      sevaTypeIds: _toggle(_f.sevaTypeIds, s.id, on),
                    ),
                  ),
                ),
            ]),
          ],
          if (categories.isNotEmpty) ...[
            label(l10n.searchCategories),
            chips([
              for (final c in categories)
                FilterChip(
                  key: Key('filter-category-${c.id}'),
                  label: Text(localName(c.name, c.nameGu, lang)),
                  selected: _f.categoryIds.contains(c.id),
                  onSelected: (on) => setState(
                    () => _f = _f.copyWith(
                      categoryIds: _toggle(_f.categoryIds, c.id, on),
                    ),
                  ),
                ),
            ]),
          ],
          if (canAssociation) ...[
            label(l10n.searchAssociation),
            chips([
              for (final s in AssociationStatus.values)
                FilterChip(
                  key: Key('filter-assoc-${s.code}'),
                  label: Text(associationLabel(l10n, s)),
                  selected: _f.association.contains(s.code),
                  onSelected: (on) => setState(
                    () => _f = _f.copyWith(
                      association: _toggle(_f.association, s.code, on),
                    ),
                  ),
                ),
            ]),
          ],
        ],
      ),
    );
  }
}
