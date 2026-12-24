import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/map/map_config.dart';
import '../../l10n/generated/app_localizations.dart';

/// The map the user last chose. The Map tab and the location picker share it
/// until the app closes.
final mapBaseProvider = NotifierProvider<MapBaseNotifier, MapBase>(
  MapBaseNotifier.new,
);

class MapBaseNotifier extends Notifier<MapBase> {
  @override
  MapBase build() => MapBase.street;

  void choose(MapBase base) => state = base;
}

/// Whether the satellite photos are sharp enough to place a pin on a house.
/// Those that need no key are not: up close they are only a blur.
final satelliteShowsHousesProvider = Provider<bool>(
  (ref) => satellite.showsHouses,
);

/// "Street map | Satellite", drawn on top of the map.
class MapBaseSwitch extends ConsumerWidget {
  const MapBaseSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 2,
      color: scheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: SegmentedButton<MapBase>(
        key: const Key('map-base'),
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
        ),
        segments: [
          ButtonSegment(
            value: MapBase.street,
            icon: const Icon(Icons.map_outlined),
            label: Text(l10n.mapStreet),
          ),
          ButtonSegment(
            value: MapBase.satellite,
            icon: const Icon(Icons.satellite_alt_outlined),
            label: Text(l10n.mapSatellite),
          ),
        ],
        selected: {ref.watch(mapBaseProvider)},
        onSelectionChanged: (s) =>
            ref.read(mapBaseProvider.notifier).choose(s.single),
      ),
    );
  }
}

/// The credits the map licences require, readable on any map.
class MapCredits extends StatelessWidget {
  const MapCredits({required this.base, super.key});

  final MapBase base;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          mapCredits(base),
          textAlign: TextAlign.end,
          style: theme.textTheme.labelSmall,
        ),
      ),
    );
  }
}
