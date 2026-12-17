import '../map/map_point.dart';
import 'address_models.dart';

/// Devotee addresses. The database checks permission and area on every call.
abstract interface class AddressRepository {
  Future<AddressBook> addresses(String devoteeId, {bool includeHistory});

  Future<String> add(String devoteeId, AddressDraft draft);

  /// Closes [addressId] on [from] and opens the new address (BR-10).
  Future<String> change(
    String addressId,
    AddressDraft draft, {
    required String reason,
    DateTime? from,
  });

  /// Fixes a typing mistake or sets the pin, in place.
  Future<void> correct(String addressId, AddressDraft draft);

  /// Ends a temporary or business address.
  Future<void> end(String addressId, {required String reason, DateTime? on});

  Future<void> verify(String addressId, VerificationStatus status);

  /// Where the map picker opens for a place, or null if nothing is known.
  Future<MapView?> centreFor(String geoUnitId);
}
