import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../photo/photo_providers.dart';
import 'map_models.dart';
import 'map_repository.dart';
import 'supabase_map_repository.dart';

final mapRepositoryProvider = Provider<MapRepository>(
  (ref) => SupabaseMapRepository(Supabase.instance.client),
);

final mapCardProvider = FutureProvider.autoDispose.family<MapCard, String>(
  (ref, addressId) => ref.watch(mapRepositoryProvider).card(addressId),
);

/// The small photo for a card, when the user may see it.
final mapThumbProvider = FutureProvider.autoDispose.family<String?, String>(
  (ref, devoteeId) async =>
      (await ref.watch(photoRepositoryProvider).thumbs([devoteeId]))[devoteeId],
);
