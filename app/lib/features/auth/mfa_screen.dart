import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/auth_repository.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import 'setup_qr.dart';

/// What the second-factor screen needs: an existing authenticator to check,
/// or a new one to set up.
class SecondFactorStep {
  const SecondFactorStep.challenge(this.factorId) : enrollment = null;
  SecondFactorStep.enroll(TotpEnrollment this.enrollment)
    : factorId = enrollment.factorId;

  final String factorId;
  final TotpEnrollment? enrollment;
}

final secondFactorStepProvider = FutureProvider.autoDispose<SecondFactorStep>((
  ref,
) async {
  final repo = ref.watch(authRepositoryProvider);
  final existing = await repo.verifiedTotpFactorId();
  if (existing != null) return SecondFactorStep.challenge(existing);
  return SecondFactorStep.enroll(await repo.enrollTotp());
});

/// Admin roles need a code from an authenticator app. First time: set it up.
/// After that: enter the current code at each sign-in.
class MfaScreen extends ConsumerStatefulWidget {
  const MfaScreen({super.key});

  @override
  ConsumerState<MfaScreen> createState() => _MfaScreenState();
}

class _MfaScreenState extends ConsumerState<MfaScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify(String factorId) async {
    final l10n = AppLocalizations.of(context);
    if (!isSixDigitCode(_code.text)) {
      setState(() => _error = l10n.errorInvalidCode);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .verifyTotp(factorId: factorId, code: _code.text.trim());
      // The new session (aal2) reloads the profile and the router moves on.
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final step = ref.watch(secondFactorStepProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.mfaTitle),
        actions: [
          TextButton(
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
            child: Text(l10n.signOut),
          ),
        ],
      ),
      body: AsyncView(
        value: step,
        onRetry: () => ref.invalidate(secondFactorStepProvider),
        builder: (s) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (s.enrollment case final enrollment?) ...[
              Text(l10n.mfaEnrollIntro),
              const SizedBox(height: 16),
              if (kIsWeb) ...[
                Text(l10n.mfaScanQr),
                const SizedBox(height: 8),
                SetupQr(enrollment.uri),
                const SizedBox(height: 16),
              ],
              Text(
                l10n.mfaSecretLabel,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              SelectableText(
                enrollment.secret,
                key: const Key('totp-secret'),
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontFamily: 'monospace'),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: enrollment.secret),
                      );
                      if (context.mounted) showMessage(context, l10n.mfaCopied);
                    },
                    icon: const Icon(Icons.copy),
                    label: Text(l10n.mfaCopy),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri.parse(enrollment.uri)),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(l10n.mfaOpenApp),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ] else ...[
              Text(l10n.mfaChallengeIntro),
              const SizedBox(height: 24),
            ],
            TextField(
              key: const Key('totp-code'),
              controller: _code,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              onSubmitted: (_) => _busy ? null : _verify(s.factorId),
              decoration: InputDecoration(
                labelText: l10n.codeLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('totp-verify'),
              onPressed: _busy ? null : () => _verify(s.factorId),
              child: Text(l10n.mfaVerify),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 32),
            Text(
              l10n.mfaLostPhone,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
