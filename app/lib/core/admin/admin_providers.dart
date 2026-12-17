import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_models.dart';
import 'admin_repository.dart';
import 'supabase_admin_repository.dart';

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => SupabaseAdminRepository(Supabase.instance.client),
);

final adminUsersProvider = FutureProvider.autoDispose<List<AdminUser>>(
  (ref) => ref.watch(adminRepositoryProvider).listUsers(),
);

final rolesProvider = FutureProvider.autoDispose<List<RoleInfo>>(
  (ref) => ref.watch(adminRepositoryProvider).listRoles(),
);

final permissionCatalogProvider =
    FutureProvider.autoDispose<List<PermissionInfo>>(
      (ref) => ref.watch(adminRepositoryProvider).listPermissions(),
    );
