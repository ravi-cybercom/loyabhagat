import '../devotee/devotee_search.dart';
import 'map_models.dart';

/// The devotee map (M12). The database decides which pins the user may see.
abstract interface class MapRepository {
  /// Pins inside [bounds] that match [filters], or groups of them when there
  /// are too many to send one by one.
  Future<MapPointsResult> points(MapBounds bounds, DevoteeFilters filters);

  /// The summary card for one pin.
  Future<MapCard> card(String addressId);
}
