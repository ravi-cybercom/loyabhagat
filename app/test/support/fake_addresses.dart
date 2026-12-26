import 'package:loya_bhagat/core/address/address_models.dart';
import 'package:loya_bhagat/core/address/address_repository.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/map/location_service.dart';
import 'package:loya_bhagat/core/map/map_config.dart';
import 'package:loya_bhagat/core/map/map_point.dart';
import 'package:loya_bhagat/features/map/picker_map.dart';
import 'package:material_ui/material_ui.dart';

/// In-memory AddressRepository, following the database's rules on history.
class FakeAddressRepository implements AddressRepository {
  final byDevotee = <String, List<Address>>{};
  final calls = <String>[];
  final drafts = <AddressDraft>[];
  final points = <String, MapPoint?>{};
  bool canEdit = true;
  bool canViewCoordinates = false;
  bool? outsideHomeCity;
  bool? outsideBranchArea;
  int _next = 1;

  /// Adds a current address without going through [add].
  Address seed(
    String devoteeId,
    AddressType type, {
    String place = 'Ahmedabad',
    String geoUnitId = 'amd',
    MapPoint? point,
    String? fullAddress,
    HouseOwnership? ownership = HouseOwnership.owned,
  }) {
    final id = 'a${_next++}';
    points[id] = point;
    final a = Address(
      id: id,
      type: type,
      geoUnitId: geoUnitId,
      place: place,
      ownership: type.hasOwnership ? ownership : null,
      fullAddress: fullAddress,
      hasLocation: point != null,
      validFrom: DateTime(2020),
    );
    byDevotee.putIfAbsent(devoteeId, () => []).add(a);
    return a;
  }

  Address _visible(Address a) => Address(
    id: a.id,
    type: a.type,
    geoUnitId: a.geoUnitId,
    place: a.place,
    placeGu: a.placeGu,
    ownership: a.ownership,
    landmark: a.landmark,
    fullAddress: a.fullAddress,
    postalCode: a.postalCode,
    hasLocation: points[a.id] != null,
    point: canViewCoordinates ? points[a.id] : null,
    verification: a.verification,
    validFrom: a.validFrom,
    validTo: a.validTo,
    changeReason: a.changeReason,
    stayReason: a.stayReason,
    employmentLocation: a.employmentLocation,
    expectedReturn: a.expectedReturn,
    actualReturn: a.actualReturn,
  );

  @override
  Future<AddressBook> addresses(
    String devoteeId, {
    bool includeHistory = false,
  }) async {
    calls.add('addresses:$devoteeId:$includeHistory');
    final all = byDevotee[devoteeId] ?? const [];
    return AddressBook(
      addresses: [
        for (final a in all)
          if (includeHistory || a.isCurrent) _visible(a),
      ],
      canEdit: canEdit,
      canViewCoordinates: canViewCoordinates,
      outsideHomeCity: outsideHomeCity,
      outsideBranchArea: outsideBranchArea,
    );
  }

  Address _fromDraft(
    String id,
    AddressDraft d,
    DateTime from, {
    Address? old,
  }) => Address(
    id: id,
    type: d.type,
    geoUnitId: d.geoUnitId ?? old!.geoUnitId,
    place: d.geoUnitId == null || d.geoUnitId == old?.geoUnitId
        ? (old?.place ?? d.geoUnitId!)
        : d.geoUnitId!,
    ownership: d.ownership,
    landmark: d.landmark,
    fullAddress: d.fullAddress,
    postalCode: d.postalCode,
    stayReason: d.stayReason,
    employmentLocation: d.employmentLocation,
    expectedReturn: d.expectedReturn,
    validFrom: from,
  );

  Address _end(Address a, DateTime on, String reason) => Address(
    id: a.id,
    type: a.type,
    geoUnitId: a.geoUnitId,
    place: a.place,
    ownership: a.ownership,
    fullAddress: a.fullAddress,
    validFrom: a.validFrom,
    validTo: on,
    changeReason: reason,
    actualReturn: a.type == AddressType.temporary ? on : null,
  );

  (String, int) _find(String id) {
    for (final e in byDevotee.entries) {
      final i = e.value.indexWhere((a) => a.id == id);
      if (i >= 0) return (e.key, i);
    }
    throw const AppException('not found');
  }

  @override
  Future<String> add(String devoteeId, AddressDraft draft) async {
    calls.add('add:$devoteeId:${draft.type.code}');
    drafts.add(draft);
    final list = byDevotee.putIfAbsent(devoteeId, () => []);
    if (draft.type.isSingle &&
        list.any((a) => a.isCurrent && a.type == draft.type)) {
      throw const AppException('change it instead', code: '23505');
    }
    final id = 'a${_next++}';
    points[id] = draft.point;
    list.add(_fromDraft(id, draft, draft.validFrom ?? DateTime.now()));
    return id;
  }

  @override
  Future<String> change(
    String addressId,
    AddressDraft draft, {
    required String reason,
    DateTime? from,
  }) async {
    calls.add('change:$addressId:$reason');
    drafts.add(draft);
    final (devotee, i) = _find(addressId);
    final list = byDevotee[devotee]!;
    final old = list[i];
    final on = from ?? DateTime.now();
    list[i] = _end(old, on, reason);
    final id = 'a${_next++}';
    points[id] = draft.point;
    list.add(_fromDraft(id, draft, on, old: old));
    return id;
  }

  @override
  Future<void> correct(String addressId, AddressDraft draft) async {
    calls.add('correct:$addressId:${draft.sendPoint}');
    drafts.add(draft);
    final (devotee, i) = _find(addressId);
    final list = byDevotee[devotee]!;
    final old = list[i];
    if (draft.sendPoint) points[addressId] = draft.point;
    list[i] = _fromDraft(addressId, draft, old.validFrom, old: old);
  }

  @override
  Future<void> end(
    String addressId, {
    required String reason,
    DateTime? on,
  }) async {
    calls.add('end:$addressId:$reason');
    final (devotee, i) = _find(addressId);
    final list = byDevotee[devotee]!;
    list[i] = _end(list[i], on ?? DateTime.now(), reason);
  }

  @override
  Future<void> verify(String addressId, VerificationStatus status) async {
    calls.add('verify:$addressId:${status.code}');
  }

  @override
  Future<MapView?> centreFor(String geoUnitId) async {
    calls.add('centre:$geoUnitId');
    return const MapView(MapPoint(23.0225, 72.5714), 12);
  }
}

class FakeLocationService implements LocationService {
  FakeLocationService([this.result = const MapPoint(23.01, 72.6, 'gps')]);

  MapPoint result;
  AppException? failWith;

  @override
  Future<MapPoint> currentPosition() async {
    if (failWith != null) throw failWith!;
    return result;
  }
}

/// Stands in for the real map: shows the centre and a button that "drags"
/// the map a little, as a finger would.
Widget fakePickerMap(
  MapView initial,
  PickerMapController controller,
  MapBase base,
) => ListenableBuilder(
  listenable: controller,
  builder: (context, _) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Text('base ${base.name}'),
      Text(
        'centre ${controller.centre.latitude.toStringAsFixed(4)},'
        '${controller.centre.longitude.toStringAsFixed(4)}',
        key: const Key('fake-map-centre'),
      ),
      TextButton(
        key: const Key('fake-map-drag'),
        onPressed: () => controller.centre = MapPoint(
          controller.centre.latitude + 0.001,
          controller.centre.longitude,
        ),
        child: const Text('drag'),
      ),
    ],
  ),
);
