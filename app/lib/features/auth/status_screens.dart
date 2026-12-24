import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandMark(),
          SizedBox(height: AppSpace.lg),
          SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ],
      ),
    ),
  );
}

/// The app's sign on the first screens: a location mark on an accent disc.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return ExcludeSemantics(
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
        child: Icon(
          Icons.location_on,
          size: 36,
          color: Theme.of(context).colorScheme.onPrimary,
        ),
      ),
    );
  }
}

/// A full-screen message with sign-out (and optionally retry).
class _MessageScreen extends ConsumerWidget {
  const _MessageScreen({
    required this.icon,
    required this.title,
    required this.body,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: EmptyState(
        icon: icon,
        text: body,
        action: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            if (onRetry != null)
              FilledButton(onPressed: onRetry, child: Text(l10n.retry)),
            OutlinedButton(
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              child: Text(l10n.signOut),
            ),
          ],
        ),
      ),
    );
  }
}

class AccountDisabledScreen extends StatelessWidget {
  const AccountDisabledScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _MessageScreen(
      icon: Icons.lock_outline,
      title: l10n.accountDisabledTitle,
      body: l10n.accountDisabledBody,
    );
  }
}

class SessionErrorScreen extends ConsumerWidget {
  const SessionErrorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final error = ref.watch(profileProvider).error;
    return _MessageScreen(
      icon: Icons.cloud_off_outlined,
      title: l10n.sessionErrorTitle,
      body: error == null ? l10n.sessionErrorBody : '$error',
      onRetry: () => ref.invalidate(profileProvider),
    );
  }
}
