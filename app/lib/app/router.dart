import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_providers.dart';
import '../features/auth/sign_in_screen.dart';
import '../l10n/generated/app_localizations.dart';
import 'destinations.dart';
import 'shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/home',
    redirect: (context, state) {
      // Never let a user open a tab they are not allowed to see, even by deep
      // link. (The database still enforces access on every request.)
      final permissions = ref.read(permissionsProvider);
      final allowed = destinationsFor(permissions).map((d) => d.path);
      final tab = allDestinations.where(
        (d) => state.matchedLocation.startsWith(d.path),
      );
      if (tab.isNotEmpty && !allowed.contains(tab.first.path)) return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/sign-in',
        builder: (context, state) => const SignInScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (c, s) => _placeholder(c, (l) => l.navHome, 'M13'),
          ),
          GoRoute(
            path: '/devotees',
            builder: (c, s) => _placeholder(c, (l) => l.navDevotees, 'M4'),
          ),
          GoRoute(
            path: '/families',
            builder: (c, s) => _placeholder(c, (l) => l.navFamilies, 'M9'),
          ),
          GoRoute(
            path: '/my-family',
            builder: (c, s) => _placeholder(c, (l) => l.navMyFamily, 'M11'),
          ),
          GoRoute(
            path: '/map',
            builder: (c, s) => _placeholder(c, (l) => l.navMap, 'M12'),
          ),
          GoRoute(
            path: '/menu',
            builder: (c, s) => _placeholder(c, (l) => l.navMenu, 'M2'),
          ),
        ],
      ),
    ],
  );
});

Widget _placeholder(
  BuildContext context,
  String Function(AppLocalizations) title,
  String module,
) => PlaceholderScreen(
  title: title(AppLocalizations.of(context)),
  module: module,
);
