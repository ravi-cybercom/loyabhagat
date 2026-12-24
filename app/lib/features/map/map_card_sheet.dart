import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/map/map_models.dart';
import '../../core/map/map_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../addresses/address_labels.dart';
import '../devotees/devotee_labels.dart';
import '../geography/geo_widgets.dart';
import '../lifecycle/lifecycle_labels.dart';
import '../photos/photo_widgets.dart';
import 'devotee_map.dart';

/// MAP-03: the summary card for one pin.
Future<void> showMapCard(BuildContext context, String addressId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => MapCardSheet(addressId: addressId),
    );

class MapCardSheet extends ConsumerWidget {
  const MapCardSheet({required this.addressId, super.key});

  final String addressId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = ref.watch(mapCardProvider(addressId));
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: 160,
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      child: AsyncView(
        value: card,
        onRetry: () => ref.invalidate(mapCardProvider(addressId)),
        builder: (c) => _CardBody(card: c),
      ),
    );
  }
}

class _CardBody extends ConsumerWidget {
  const _CardBody({required this.card});

  final MapCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final gu = languageOf(context) == 'gu';
    final c = card;
    final name = gu ? c.fullNameGu ?? c.fullName : c.fullName;
    final branch = gu ? c.branchNameGu ?? c.branchName : c.branchName;
    final category = gu ? c.categoryNameGu ?? c.categoryName : c.categoryName;
    final place = gu ? c.placeGu ?? c.place : c.place;
    final canOpen = ref.watch(permissionsProvider).has(Permission.devoteeRead);
    final thumb = c.canViewPhoto
        ? ref.watch(mapThumbProvider(c.devoteeId)).value
        : null;
    final initial = name.isEmpty ? '?' : name.characters.first;
    final about = [
      c.devoteeCode,
      ?genderLabel(l10n, c.gender),
      if (c.age != null) l10n.mapAge(c.age!),
    ].where((s) => s.isNotEmpty).join(', ');

    Widget line(IconData icon, String text, {Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );

    return ListView(
      key: const Key('map-card'),
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Row(
          children: [
            PhotoAvatar(path: thumb, radius: 28, fallback: Text(initial)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleMedium),
                  if (about.isNotEmpty)
                    Text(about, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            Chip(
              key: const Key('map-card-type'),
              avatar: CircleAvatar(
                backgroundColor: pinColours[c.addressType],
                radius: 6,
              ),
              label: Text(addressTypeLabel(l10n, c.addressType)),
              visualDensity: VisualDensity.compact,
            ),
            if (c.deceased)
              Chip(
                label: Text(l10n.devoteeDeceased),
                visualDensity: VisualDensity.compact,
              ),
            if (c.archived)
              Chip(
                label: Text(l10n.devoteeArchived),
                visualDensity: VisualDensity.compact,
              ),
            if (c.association != null)
              Chip(
                key: const Key('map-card-association'),
                label: Text(associationLabel(l10n, c.association!)),
                visualDensity: VisualDensity.compact,
              ),
            if (category != null)
              Chip(
                key: const Key('map-card-category'),
                label: Text(category),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (place != null || c.fullAddress != null)
          line(
            Icons.place_outlined,
            [?c.fullAddress, ?c.landmark, ?place, ?c.postalCode].join(', '),
            key: const Key('map-card-address'),
          ),
        if (c.stayReason != null)
          line(
            Icons.info_outline,
            '${l10n.addressStayReason}: ${c.stayReason}',
          ),
        if (c.expectedReturn != null)
          line(
            Icons.event_outlined,
            '${l10n.addressExpectedReturn}: '
            '${DateFormat.yMMMd().format(c.expectedReturn!)}',
          ),
        if (branch != null) line(Icons.account_tree_outlined, branch),
        if (c.mobile != null)
          Row(
            children: [
              Expanded(child: line(Icons.phone_outlined, c.mobile!)),
              IconButton(
                key: const Key('map-card-call'),
                tooltip: l10n.devoteeCall,
                icon: const Icon(Icons.call_outlined),
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: c.mobile)),
              ),
            ],
          ),
        if (c.whatsapp != null)
          Row(
            children: [
              Expanded(child: line(Icons.chat_outlined, c.whatsapp!)),
              IconButton(
                key: const Key('map-card-whatsapp'),
                tooltip: l10n.devoteeContactWhatsapp,
                icon: const Icon(Icons.chat_outlined),
                onPressed: () => launchUrl(
                  Uri.https(
                    'wa.me',
                    '/${c.whatsapp!.replaceAll(RegExp(r'\D'), '')}',
                  ),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: const Key('map-card-navigate'),
                icon: const Icon(Icons.directions_outlined),
                label: Text(l10n.mapNavigate),
                onPressed: () => _navigate(c),
              ),
            ),
            if (canOpen) ...[
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('map-card-open'),
                  icon: const Icon(Icons.person_outline),
                  label: Text(l10n.mapOpenRecord),
                  onPressed: () {
                    final router = GoRouter.of(context);
                    Navigator.of(context).pop();
                    router.push('/devotees/${c.devoteeId}');
                  },
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  /// Opens the phone's own map app; without one, openstreetmap.org.
  Future<void> _navigate(MapCard c) async {
    var opened = false;
    try {
      // Browsers cannot open geo: links.
      opened =
          !kIsWeb &&
          await launchUrl(c.geoUri, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened) {
      await launchUrl(c.point.osmUri, mode: LaunchMode.externalApplication);
    }
  }
}
