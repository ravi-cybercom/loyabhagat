import 'package:loya_bhagat/core/address/address_models.dart';
import 'package:loya_bhagat/core/devotee/devotee_search.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/map/map_config.dart';
import 'package:loya_bhagat/core/map/map_models.dart';
import 'package:loya_bhagat/core/map/map_point.dart';
import 'package:loya_bhagat/core/map/map_repository.dart';
import 'package:loya_bhagat/features/map/devotee_map.dart';
import 'package:material_ui/material_ui.dart';

/// The area the fake map reports when it first settles.
const fakeBounds = MapBounds(west: 68, south: 20, east: 75, north: 25);

/// The area after the fake "zoom in" button.
const fakeZoomedBounds = MapBounds(
  west: 72.4,
  south: 22.9,
  east: 72.7,
  north: 23.1,
);

MapPin pin(
  String id, {
  String devotee = 'd1',
  AddressType type = AddressType.currentResidential,
  bool deceased = false,
}) => MapPin(
  addressId: id,
  devoteeId: devotee,
  addressType: type,
  deceased: deceased,
  point: const MapPoint(23.02, 72.57),
);

MapCard sampleCard({
  String id = 'a1',
  bool canViewPhoto = true,
  String? category = 'Sevak',
  String? association = 'temporarily_away',
  String addressType = 'temporary',
}) => MapCard.fromJson({
  'address_id': id,
  'devotee_id': 'd1',
  'devotee_code': 'LB-00001',
  'full_name': 'Kokila Patel',
  'full_name_gu': 'કોકિલા પટેલ',
  'gender': 'female',
  'age': 41,
  'life_status': 'alive',
  'record_status': 'active',
  'branch_name': 'Ahmedabad Branch',
  'category': category == null
      ? null
      : {'id': 'c1', 'name': category, 'name_gu': null},
  'association_status': association,
  'mobile': '+919800000001',
  'whatsapp': '+919800000001',
  'can_view_photo': canViewPhoto,
  'address': {
    'address_type': addressType,
    'place': 'Andheri, Mumbai',
    'full_address': '12 Shanti Nagar',
    'landmark': null,
    'postal_code': '400053',
    'stay_reason': 'Work',
    'expected_return_date': '2027-03-31',
    'latitude': 19.1197,
    'longitude': 72.8468,
  },
});

class FakeMapRepository implements MapRepository {
  FakeMapRepository({
    this.result = const MapPointsResult(total: 0),
    Map<String, MapCard>? cards,
  }) : cards = cards ?? {};

  MapPointsResult result;

  /// When set, every bounds request inside [fakeZoomedBounds] gets this.
  MapPointsResult? zoomedResult;
  final Map<String, MapCard> cards;
  Object? pointsError;

  /// When set, answers wait for it.
  Future<void>? hold;
  final requests = <(MapBounds, DevoteeFilters)>[];

  @override
  Future<MapPointsResult> points(
    MapBounds bounds,
    DevoteeFilters filters,
  ) async {
    requests.add((bounds, filters));
    if (hold != null) await hold;
    if (pointsError != null) throw pointsError!;
    if (bounds == fakeZoomedBounds && zoomedResult != null) {
      return zoomedResult!;
    }
    return result;
  }

  @override
  Future<MapCard> card(String addressId) async {
    final c = cards[addressId];
    if (c == null) {
      throw const AppException('that pin is not on your map', code: 'P0002');
    }
    return c;
  }
}

/// Stands in for MapLibre: reports [fakeBounds] once built, lists each pin
/// as a button and each group as text.
Widget fakeDevoteeMap({
  required MapView initial,
  required MapBase base,
  required DevoteeMapController controller,
  required void Function(MapBounds bounds) onIdle,
  required void Function(MapPin pin) onPinTap,
}) => _FakeMap(
  base: base,
  controller: controller,
  onIdle: onIdle,
  onPinTap: onPinTap,
);

class _FakeMap extends StatefulWidget {
  const _FakeMap({
    required this.base,
    required this.controller,
    required this.onIdle,
    required this.onPinTap,
  });

  final MapBase base;
  final DevoteeMapController controller;
  final void Function(MapBounds bounds) onIdle;
  final void Function(MapPin pin) onPinTap;

  @override
  State<_FakeMap> createState() => _FakeMapState();
}

class _FakeMapState extends State<_FakeMap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.onIdle(fakeBounds),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final data = widget.controller.data;
      return ListView(
        padding: const EdgeInsets.only(top: 170),
        children: [
          Text('base ${widget.base.name}'),
          TextButton(
            key: const Key('fake-map-zoom'),
            onPressed: () => widget.onIdle(fakeZoomedBounds),
            child: const Text('zoom in'),
          ),
          for (final p in data.pins)
            TextButton(
              key: Key('fake-pin-${p.addressId}'),
              onPressed: () => widget.onPinTap(p),
              child: Text('pin ${p.addressId} ${p.addressType.code}'),
            ),
          for (final (i, c) in data.clusters.indexed)
            Text('group ${c.count}', key: Key('fake-group-$i')),
        ],
      );
    },
  );
}
