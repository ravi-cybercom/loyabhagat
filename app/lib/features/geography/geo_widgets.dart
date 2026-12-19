import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/geo/geo_models.dart';
import '../../core/geo/geo_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../app/theme.dart';

String levelLabel(AppLocalizations l10n, GeoLevel level) => switch (level) {
  GeoLevel.country => l10n.geoLevelCountry,
  GeoLevel.state => l10n.geoLevelState,
  GeoLevel.district => l10n.geoLevelDistrict,
  GeoLevel.city => l10n.geoLevelCity,
  GeoLevel.area => l10n.geoLevelArea,
};

String languageOf(BuildContext context) =>
    Localizations.localeOf(context).languageCode;

/// Opens a search dialog and returns the place picked, or null.
/// [excludeId] hides one place (for example the place being moved).
Future<GeoHit?> showGeoPicker(
  BuildContext context, {
  String? title,
  String? excludeId,
}) => showDialog<GeoHit>(
  context: context,
  builder: (_) => GeoPickerDialog(title: title, excludeId: excludeId),
);

class GeoPickerDialog extends ConsumerStatefulWidget {
  const GeoPickerDialog({this.title, this.excludeId, super.key});

  final String? title;
  final String? excludeId;

  @override
  ConsumerState<GeoPickerDialog> createState() => _GeoPickerDialogState();
}

class _GeoPickerDialogState extends ConsumerState<GeoPickerDialog> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<GeoHit> _hits = const [];
  bool _searching = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(text));
  }

  Future<void> _search(String text) async {
    final q = text.trim();
    if (q.length < 2) {
      setState(() => _hits = const []);
      return;
    }
    setState(() => _searching = true);
    try {
      final hits = await ref.read(geoRepositoryProvider).search(q);
      if (!mounted || _query.text.trim() != q) return;
      setState(() {
        _hits = [
          for (final h in hits)
            if (h.id != widget.excludeId) h,
        ];
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final gu = languageOf(context) == 'gu';
    final tooShort = _query.text.trim().length < 2;
    return AlertDialog(
      title: Text(widget.title ?? l10n.geoSearch),
      content: SizedBox(
        width: 420,
        height: 360,
        child: Column(
          spacing: AppSpace.field,
          children: [
            TextField(
              key: const Key('geo-search'),
              controller: _query,
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.geoSearchHint,
              ),
              onChanged: _onChanged,
            ),
            if (_searching) const LinearProgressIndicator(),
            Expanded(
              child: _error != null
                  ? Center(child: Text(_error!))
                  : _hits.isEmpty
                  ? Center(
                      child: Text(
                        tooShort || _searching ? '' : l10n.geoNoMatch,
                      ),
                    )
                  : ListView(
                      children: [
                        for (final h in _hits)
                          ListTile(
                            key: Key('geo-hit-${h.id}'),
                            title: Text(
                              gu ? (h.fullNameGu ?? h.fullName) : h.fullName,
                            ),
                            subtitle: Text(levelLabel(l10n, h.level)),
                            onTap: () => Navigator.pop(context, h),
                          ),
                      ],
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
      ],
    );
  }
}
