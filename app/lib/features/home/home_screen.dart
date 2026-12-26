import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../l10n/generated/app_localizations.dart';
import '../dashboard/dashboard_screen.dart';
import '../registration/registration_screens.dart';
import '../registration/self_screens.dart';
import '../../app/theme.dart';
import '../../shared/layout.dart';

/// Home tab. Staff with dashboard.view see the dashboard (M13). Someone with
/// no access yet sees their registration (REG-01/02); a devotee sees their
/// own record and requests.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(profileProvider).value;
    final permissions = ref.watch(permissionsProvider);
    final name = profile?.displayName;
    if (permissions.has(Permission.dashboardView)) {
      return const DashboardScreen();
    }

    return PageScaffold(
      title: l10n.navHome,
      body: ListView(
        padding: const EdgeInsets.all(AppSpace.page),
        children: [
          Text(
            name == null ? l10n.homeWelcomeNoName : l10n.homeWelcome(name),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          if (profile != null &&
              permissions.isEmpty &&
              profile.devoteeId == null)
            const RegistrationHome()
          else if (profile?.devoteeId != null &&
              permissions.has(Permission.selfRead))
            const DevoteeHome()
          else
            Text(
              permissions.isEmpty ? l10n.homeNoAccess : l10n.homeUseTabs,
              key: const Key('home-body'),
            ),
        ],
      ),
    );
  }
}
