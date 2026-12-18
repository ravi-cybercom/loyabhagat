import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'request_models.dart';
import 'request_repository.dart';
import 'supabase_request_repository.dart';

final requestRepositoryProvider = Provider<RequestRepository>(
  (ref) => SupabaseRequestRepository(Supabase.instance.client),
);

final myRegistrationProvider = FutureProvider.autoDispose<SentRequest?>(
  (ref) => ref.watch(requestRepositoryProvider).myRegistration(),
);

final registrationBranchesProvider =
    FutureProvider.autoDispose<List<BranchChoice>>(
      (ref) => ref.watch(requestRepositoryProvider).registrationBranches(),
    );

final myProfileProvider = FutureProvider.autoDispose<MyProfile>(
  (ref) => ref.watch(requestRepositoryProvider).myProfile(),
);

final myFamilyProvider = FutureProvider.autoDispose<MyFamily>(
  (ref) => ref.watch(requestRepositoryProvider).myFamily(),
);

final myRequestsProvider = FutureProvider.autoDispose<List<SentRequest>>(
  (ref) => ref.watch(requestRepositoryProvider).myRequests(),
);

final registrationListProvider = FutureProvider.autoDispose
    .family<List<RegistrationRow>, RequestStatus>(
      (ref, status) =>
          ref.watch(requestRepositoryProvider).registrations(status: status),
    );

final registrationDetailProvider = FutureProvider.autoDispose
    .family<RegistrationDetail, String>(
      (ref, id) => ref.watch(requestRepositoryProvider).registration(id),
    );

final changeRequestListProvider = FutureProvider.autoDispose
    .family<List<ChangeRequestRow>, RequestStatus>(
      (ref, status) =>
          ref.watch(requestRepositoryProvider).changeRequests(status: status),
    );

final changeRequestDetailProvider = FutureProvider.autoDispose
    .family<ChangeRequestDetail, String>(
      (ref, id) => ref.watch(requestRepositoryProvider).changeRequest(id),
    );

final reviewCountsProvider = FutureProvider.autoDispose<ReviewCounts>(
  (ref) => ref.watch(requestRepositoryProvider).reviewCounts(),
);
