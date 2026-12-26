import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_providers.dart';
import '../core/auth/gate.dart';
import '../core/auth/permissions.dart';
import '../core/devotee/devotee_search.dart';
import '../features/admin/roles_screen.dart';
import '../features/admin/user_detail_screen.dart';
import '../features/admin/users_screen.dart';
import '../features/audit/audit_screens.dart';
import '../features/auth/mfa_screen.dart';
import '../features/auth/set_password_screen.dart';
import '../features/branches/branches_screen.dart';
import '../features/dashboard/dashboard_charts.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/addresses/address_form_screen.dart';
import '../features/devotees/devotee_form_screen.dart';
import '../features/devotees/devotee_list_screen.dart';
import '../features/devotees/devotee_profile_screen.dart';
import '../features/families/family_tree_screen.dart';
import '../features/families/marriage_screen.dart';
import '../features/families/relationship_types_screen.dart';
import '../features/geography/geography_screen.dart';
import '../features/auth/sign_in_screen.dart';
import '../features/auth/status_screens.dart';
import '../features/deletion/deletion_screens.dart';
import '../features/home/home_screen.dart';
import '../features/import/import_screens.dart';
import '../features/lookups/categories_screen.dart';
import '../features/lookups/sant_screens.dart';
import '../features/lookups/seva_types_screen.dart';
import '../features/map/map_screen.dart';
import '../features/menu/menu_screen.dart';
import '../features/registration/registration_screens.dart';
import '../features/registration/review_screens.dart';
import '../features/registration/self_screens.dart';
import '../features/settings/settings_screen.dart';
import 'destinations.dart';
import 'route_extra.dart';
import 'shell.dart';

/// Whether a bottom-tab path is visible for these permissions, or null if the
/// location is not a tab.
bool? tabAllowedFor(PermissionSet permissions, String location) {
  final tab = allDestinations.where((d) => location.startsWith(d.path));
  if (tab.isEmpty) return null;
  return destinationsFor(permissions).any((d) => d.path == tab.first.path);
}

final routerProvider = Provider<GoRouter>((ref) {
  // Re-run the redirect whenever the session or permissions change.
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(gateProvider, (_, _) => refresh.value++)
    ..listen(permissionsProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  // The page the browser was opened on. The session is still loading then, so
  // keep the page and go to it once the user is known; without this a refresh
  // or a saved link always ends on Home. Signing out forgets it.
  Uri? opened;
  var starting = true;

  return GoRouter(
    initialLocation: '/home',
    extraCodec: const RouteExtraCodec(),
    refreshListenable: refresh,
    redirect: (context, state) {
      final permissions = ref.read(permissionsProvider);
      final gate = ref.read(gateProvider);
      final target = redirectFor(
        gate: gate,
        location: state.matchedLocation,
        permissions: permissions,
        tabAllowed: (l) => tabAllowedFor(permissions, l),
      );
      final atGate = isGateLocation(state.matchedLocation);
      if (gate == Gate.ready) {
        starting = false;
        // The session and the permissions each trigger this redirect, so keep
        // the page for the second one too.
        if (atGate && opened != null) return '$opened';
      } else if (starting && !atGate) {
        opened ??= state.uri;
      } else if (!starting && gate == Gate.signedOut) {
        opened = null;
      }
      return target;
    },
    routes: [
      GoRoute(path: '/splash', builder: (c, s) => const SplashScreen()),
      GoRoute(path: '/sign-in', builder: (c, s) => const SignInScreen()),
      GoRoute(path: '/mfa', builder: (c, s) => const MfaScreen()),
      GoRoute(
        path: '/set-password',
        builder: (c, s) => const SetPasswordScreen(),
      ),
      GoRoute(
        path: '/account-disabled',
        builder: (c, s) => const AccountDisabledScreen(),
      ),
      GoRoute(
        path: '/session-error',
        builder: (c, s) => const SessionErrorScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (c, s) => const HomeScreen(),
            routes: [
              GoRoute(
                path: 'register',
                builder: (c, s) => const RegistrationFormScreen(),
              ),
              GoRoute(
                path: 'devotees',
                builder: (c, s) {
                  final drill = s.extra is DashboardDrill
                      ? s.extra! as DashboardDrill
                      : null;
                  return DevoteeListScreen(
                    initialFilters: drill?.filters,
                    title: drill?.title,
                  );
                },
              ),
              GoRoute(
                path: 'report/:chart',
                builder: (c, s) => DashboardReportScreen(
                  chart:
                      DashboardChart.fromName(s.pathParameters['chart']) ??
                      DashboardChart.gender,
                  filters: s.extra is DevoteeFilters
                      ? s.extra! as DevoteeFilters
                      : const DevoteeFilters(),
                ),
              ),
              GoRoute(
                path: 'request-change',
                builder: (c, s) => ChangeRequestFormScreen(
                  fixRequestId: s.uri.queryParameters['fix'],
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/devotees',
            // A new search from the top bar is a new list.
            builder: (c, s) {
              final q = s.uri.queryParameters['q'] ?? '';
              return DevoteeListScreen(
                key: ValueKey(q),
                initialFilters: q.isEmpty ? null : DevoteeFilters(query: q),
              );
            },
            routes: [
              GoRoute(
                path: 'new',
                // From the family tree: a new father (say) of a devotee.
                builder: (c, s) => DevoteeFormScreen(
                  relativeOf: s.uri.queryParameters['of'],
                  relationCode: s.uri.queryParameters['as'],
                ),
              ),
              GoRoute(
                path: ':id',
                builder: (c, s) =>
                    DevoteeProfileScreen(devoteeId: s.pathParameters['id']!),
                routes: [
                  GoRoute(
                    path: 'edit',
                    builder: (c, s) =>
                        DevoteeFormScreen(devoteeId: s.pathParameters['id']),
                  ),
                  GoRoute(
                    path: 'addresses/new',
                    builder: (c, s) => AddressFormScreen(
                      devoteeId: s.pathParameters['id']!,
                      mode: AddressFormMode.add,
                    ),
                  ),
                  GoRoute(
                    path: 'addresses/:aid/change',
                    builder: (c, s) => AddressFormScreen(
                      devoteeId: s.pathParameters['id']!,
                      addressId: s.pathParameters['aid'],
                      mode: AddressFormMode.change,
                      initialReason: s.uri.queryParameters['reason'],
                      initialFrom: DateTime.tryParse(
                        s.uri.queryParameters['from'] ?? '',
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'marriage',
                    builder: (c, s) =>
                        MarriageScreen(devoteeId: s.pathParameters['id']!),
                  ),
                  GoRoute(
                    path: 'history',
                    builder: (c, s) => DevoteeHistoryScreen(
                      devoteeId: s.pathParameters['id']!,
                    ),
                  ),
                  GoRoute(
                    path: 'addresses/:aid/edit',
                    builder: (c, s) => AddressFormScreen(
                      devoteeId: s.pathParameters['id']!,
                      addressId: s.pathParameters['aid'],
                      mode: AddressFormMode.correct,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/my-family',
            builder: (c, s) => const MyFamilyScreen(),
          ),
          GoRoute(
            path: '/family-tree',
            builder: (c, s) =>
                FamilyTreeScreen(devoteeId: s.uri.queryParameters['of']),
          ),
          GoRoute(path: '/map', builder: (c, s) => const MapScreen()),
          GoRoute(
            path: '/menu',
            builder: (c, s) => const MenuScreen(),
            routes: [
              GoRoute(
                path: 'users',
                builder: (c, s) => const UsersScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (c, s) =>
                        UserDetailScreen(userId: s.pathParameters['id']!),
                  ),
                ],
              ),
              GoRoute(
                path: 'geography',
                builder: (c, s) => const GeographyScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (c, s) =>
                        GeographyScreen(parentId: s.pathParameters['id']),
                  ),
                ],
              ),
              GoRoute(
                path: 'branches',
                builder: (c, s) => const BranchesScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (c, s) =>
                        BranchDetailScreen(branchId: s.pathParameters['id']!),
                  ),
                ],
              ),
              GoRoute(
                path: 'registrations',
                builder: (c, s) => const RegistrationListScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (c, s) =>
                        RegistrationReviewScreen(id: s.pathParameters['id']!),
                  ),
                ],
              ),
              GoRoute(
                path: 'change-requests',
                builder: (c, s) => const ChangeRequestListScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (c, s) =>
                        ChangeRequestReviewScreen(id: s.pathParameters['id']!),
                  ),
                ],
              ),
              GoRoute(
                path: 'import',
                builder: (c, s) => const ImportHistoryScreen(),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (c, s) => const ImportNewScreen(),
                  ),
                  GoRoute(
                    path: ':id',
                    builder: (c, s) =>
                        ImportJobScreen(jobId: s.pathParameters['id']!),
                  ),
                ],
              ),
              GoRoute(
                path: 'categories',
                builder: (c, s) => const CategoriesScreen(),
              ),
              GoRoute(
                path: 'sants',
                builder: (c, s) => const SantsScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (c, s) =>
                        SantDetailScreen(santId: s.pathParameters['id']!),
                  ),
                ],
              ),
              GoRoute(path: 'seva', builder: (c, s) => const SevaTypesScreen()),
              GoRoute(
                path: 'relationships',
                builder: (c, s) => const RelationshipTypesScreen(),
              ),
              GoRoute(
                path: 'activity',
                builder: (c, s) => const ActivityLogScreen(),
              ),
              GoRoute(
                path: 'change-password',
                builder: (c, s) => const SetPasswordScreen(fromMenu: true),
              ),
              GoRoute(
                path: 'delete-account',
                builder: (c, s) => const DeleteAccountScreen(),
              ),
              GoRoute(
                path: 'deletion-requests',
                builder: (c, s) => const DeletionRequestsScreen(),
              ),
              GoRoute(
                path: 'settings',
                builder: (c, s) => const SettingsScreen(),
              ),
              GoRoute(
                path: 'roles',
                builder: (c, s) => const RolesScreen(),
                routes: [
                  GoRoute(
                    path: ':code',
                    builder: (c, s) =>
                        RoleDetailScreen(code: s.pathParameters['code']!),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
