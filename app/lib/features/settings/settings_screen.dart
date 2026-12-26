import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/map/map_point.dart';
import '../../core/settings/settings_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';
import '../../shared/layout.dart';

final _versionPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$');

/// ADM-10: registration on or off, where the map opens, and the consent text
/// versions. The database checks settings.manage on every change.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
  ) async {
    final l10n = AppLocalizations.of(context);
    try {
      await action();
      ref
        ..invalidate(appSettingsProvider)
        ..invalidate(consentTextsProvider);
      if (context.mounted) showMessage(context, l10n.setSaved);
    } on Object catch (e) {
      if (context.mounted) showMessage(context, '$e');
    }
  }

  Future<void> _editMapStart(
    BuildContext context,
    WidgetRef ref,
    MapView start,
  ) async {
    final view = await showDialog<MapView>(
      context: context,
      builder: (_) => _MapStartDialog(start: start),
    );
    if (view == null || !context.mounted) return;
    await _run(
      context,
      ref,
      () => ref.read(settingsRepositoryProvider).setMapStart(view),
    );
  }

  Future<void> _publish(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final text = await showDialog<_NewConsent>(
      context: context,
      builder: (_) => const _ConsentDialog(),
    );
    if (text == null || !context.mounted) return;
    try {
      await ref
          .read(settingsRepositoryProvider)
          .publishConsent(
            version: text.version,
            bodyEn: text.en,
            bodyGu: text.gu,
          );
      ref
        ..invalidate(appSettingsProvider)
        ..invalidate(consentTextsProvider);
      if (context.mounted) showMessage(context, l10n.setConsentPublished);
    } on Object catch (e) {
      if (context.mounted) showMessage(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(appSettingsProvider);
    final consents = ref.watch(consentTextsProvider);
    return PageScaffold(
      key: const Key('settings'),
      title: l10n.setTitle,
      maxWidth: PageSize.form,
      body: AsyncView(
        value: settings,
        onRetry: () => ref.invalidate(appSettingsProvider),
        builder: (s) => ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            SectionCard(
              children: [
                SwitchListTile(
                  key: const Key('set-registration'),
                  title: Text(l10n.setRegistration),
                  subtitle: Text(l10n.setRegistrationHint),
                  value: s.registrationOpen,
                  onChanged: (v) => _run(
                    context,
                    ref,
                    () => ref
                        .read(settingsRepositoryProvider)
                        .setRegistrationOpen(v),
                  ),
                ),
                ListTile(
                  key: const Key('set-map-start'),
                  leading: const Icon(Icons.map_outlined),
                  title: Text(l10n.setMapStart),
                  subtitle: Text(
                    l10n.setMapStartValue(
                      s.mapStart.centre.latitude.toStringAsFixed(4),
                      s.mapStart.centre.longitude.toStringAsFixed(4),
                      s.mapStart.zoom.toStringAsFixed(1),
                    ),
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _editMapStart(context, ref, s.mapStart),
                ),
              ],
            ),
            SectionCard(
              title: l10n.setConsentTitle,
              action: TextButton.icon(
                key: const Key('set-consent-new'),
                onPressed: () => _publish(context, ref),
                icon: const Icon(Icons.add),
                label: Text(l10n.setConsentNew),
              ),
              children: [
                AsyncView(
                  value: consents,
                  onRetry: () => ref.invalidate(consentTextsProvider),
                  builder: (list) => Column(
                    children: [
                      for (final (i, c) in list.indexed)
                        ExpansionTile(
                          shape: const Border(),
                          collapsedShape: const Border(),
                          key: Key('set-consent-${c.version}'),
                          initiallyExpanded: i == 0,
                          title: Row(
                            children: [
                              Flexible(child: Text(c.version)),
                              if (i == 0) ...[
                                const SizedBox(width: 8),
                                StatusPill(
                                  l10n.setConsentInUse,
                                  tone: PillTone.accent,
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            [
                              l10n.setConsentBy(
                                dateFormatOf(context).format(c.publishedAt),
                                c.publishedBy ?? l10n.auditSystem,
                              ),
                              l10n.setConsentAgreed(c.agreed ?? 0),
                            ].join('\n'),
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            12,
                          ),
                          expandedCrossAxisAlignment: CrossAxisAlignment.start,
                          expandedAlignment: Alignment.centerLeft,
                          children: [
                            Text(c.bodyEn),
                            const SizedBox(height: 8),
                            Text(c.bodyGu),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MapStartDialog extends StatefulWidget {
  const _MapStartDialog({required this.start});

  final MapView start;

  @override
  State<_MapStartDialog> createState() => _MapStartDialogState();
}

class _MapStartDialogState extends State<_MapStartDialog> {
  final _form = GlobalKey<FormState>();
  late final _lat = TextEditingController(
    text: '${widget.start.centre.latitude}',
  );
  late final _lng = TextEditingController(
    text: '${widget.start.centre.longitude}',
  );
  late final _zoom = TextEditingController(text: '${widget.start.zoom}');

  @override
  void dispose() {
    _lat.dispose();
    _lng.dispose();
    _zoom.dispose();
    super.dispose();
  }

  String? Function(String?) _range(String message, double min, double max) =>
      (v) {
        final n = double.tryParse(v?.trim() ?? '');
        return n == null || n < min || n > max ? message : null;
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const keyboard = TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    );
    return AlertDialog(
      title: Text(l10n.setMapStart),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('set-map-lat'),
              controller: _lat,
              keyboardType: keyboard,
              decoration: InputDecoration(labelText: l10n.setLatitude),
              validator: _range(l10n.setNumberBad, -90, 90),
            ),
            TextFormField(
              key: const Key('set-map-lng'),
              controller: _lng,
              keyboardType: keyboard,
              decoration: InputDecoration(labelText: l10n.setLongitude),
              validator: _range(l10n.setNumberBad, -180, 180),
            ),
            TextFormField(
              key: const Key('set-map-zoom'),
              controller: _zoom,
              keyboardType: keyboard,
              decoration: InputDecoration(labelText: l10n.setZoom),
              validator: _range(l10n.setNumberBad, 2, 18),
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
          key: const Key('set-map-save'),
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(
              context,
              MapView(
                MapPoint(
                  double.parse(_lat.text.trim()),
                  double.parse(_lng.text.trim()),
                ),
                double.parse(_zoom.text.trim()),
              ),
            );
          },
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

class _NewConsent {
  const _NewConsent(this.version, this.en, this.gu);

  final String version;
  final String en;
  final String gu;
}

class _ConsentDialog extends StatefulWidget {
  const _ConsentDialog();

  @override
  State<_ConsentDialog> createState() => _ConsentDialogState();
}

class _ConsentDialogState extends State<_ConsentDialog> {
  final _form = GlobalKey<FormState>();
  final _version = TextEditingController();
  final _en = TextEditingController();
  final _gu = TextEditingController();

  @override
  void dispose() {
    _version.dispose();
    _en.dispose();
    _gu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String? body(String? v) {
      final n = v?.trim().length ?? 0;
      return n < 20 || n > 4000 ? l10n.setConsentTooShort : null;
    }

    return AlertDialog(
      title: Text(l10n.setConsentNew),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            spacing: AppSpace.field,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('set-consent-version'),
                controller: _version,
                decoration: InputDecoration(
                  labelText: l10n.setConsentVersion,
                  hintText: l10n.setConsentVersionHint,
                ),
                validator: (v) => _versionPattern.hasMatch(v?.trim() ?? '')
                    ? null
                    : l10n.setConsentVersionBad,
              ),
              TextFormField(
                key: const Key('set-consent-en'),
                controller: _en,
                minLines: 3,
                maxLines: 8,
                decoration: InputDecoration(labelText: l10n.setConsentEn),
                validator: body,
              ),
              TextFormField(
                key: const Key('set-consent-gu'),
                controller: _gu,
                minLines: 3,
                maxLines: 8,
                decoration: InputDecoration(labelText: l10n.setConsentGu),
                validator: body,
              ),
              Text(l10n.setConsentConfirm),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('set-consent-publish'),
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(
              context,
              _NewConsent(
                _version.text.trim(),
                _en.text.trim(),
                _gu.text.trim(),
              ),
            );
          },
          child: Text(l10n.setConsentPublish),
        ),
      ],
    );
  }
}
