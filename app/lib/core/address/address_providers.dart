import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'address_models.dart';
import 'address_repository.dart';
import 'supabase_address_repository.dart';

final addressRepositoryProvider = Provider<AddressRepository>(
  (ref) => SupabaseAddressRepository(Supabase.instance.client),
);

/// A devotee's addresses; the flag adds ended ones.
final addressBookProvider = FutureProvider.autoDispose
    .family<AddressBook, (String, bool)>(
      (ref, key) => ref
          .watch(addressRepositoryProvider)
          .addresses(key.$1, includeHistory: key.$2),
    );
