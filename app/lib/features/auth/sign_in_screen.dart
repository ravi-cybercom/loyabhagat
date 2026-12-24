import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../../shared/ui.dart';
import 'status_screens.dart';

/// Sign in with Google, or by email: a link that opens the app, or a 6-digit
/// code when the email template sends one.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  String? _codeSentTo;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() async {
    final l10n = AppLocalizations.of(context);
    final email = _email.text.trim().toLowerCase();
    if (!isValidEmail(email)) {
      setState(() => _error = l10n.errorInvalidEmail);
      return;
    }
    await _run(() async {
      await ref.read(authRepositoryProvider).sendEmailCode(email);
      if (mounted) {
        setState(() {
          _codeSentTo = email;
          _code.clear();
        });
      }
    });
  }

  Future<void> _verify() async {
    final l10n = AppLocalizations.of(context);
    final email = _codeSentTo;
    if (email == null) return;
    if (!isSixDigitCode(_code.text)) {
      setState(() => _error = l10n.errorInvalidCode);
      return;
    }
    await _run(
      () => ref
          .read(authRepositoryProvider)
          .verifyEmailCode(email: email, code: _code.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final sentTo = _codeSentTo;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandMark()),
                  const SizedBox(height: 16),
                  Text(
                    l10n.appTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.signInSubtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 32),
                  if (_error != null) ...[
                    FormError(_error!, key: const Key('sign-in-error')),
                    const SizedBox(height: 16),
                  ] else if (sentTo == null &&
                      ref.watch(signInLinkFailedProvider)) ...[
                    FormError(
                      l10n.signInLinkFailed,
                      key: const Key('sign-in-link-failed'),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (sentTo == null) ...[
                    FilledButton.icon(
                      key: const Key('google'),
                      onPressed: _busy
                          ? null
                          : () => _run(
                              ref.read(authRepositoryProvider).signInWithGoogle,
                            ),
                      icon: const Icon(Icons.account_circle_outlined),
                      label: Text(l10n.signInWithGoogle),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            l10n.signInOr,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      key: const Key('email'),
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _busy ? null : _sendCode(),
                      decoration: InputDecoration(
                        labelText: l10n.signInEmailLabel,
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      key: const Key('send-code'),
                      onPressed: _busy ? null : _sendCode,
                      child: _busy
                          ? const ButtonSpinner()
                          : Text(l10n.signInSendCode),
                    ),
                  ] else ...[
                    Text(
                      kIsWeb
                          ? l10n.signInCodeSentWeb(sentTo)
                          : l10n.signInCodeSent(sentTo),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('code'),
                      controller: _code,
                      keyboardType: TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _busy ? null : _verify(),
                      decoration: InputDecoration(labelText: l10n.codeLabel),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const Key('verify'),
                      onPressed: _busy ? null : _verify,
                      child: _busy
                          ? const ButtonSpinner()
                          : Text(l10n.signInVerify),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy ? null : _sendCode,
                      child: Text(l10n.signInResend),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _codeSentTo = null;
                              _error = null;
                            }),
                      child: Text(l10n.signInUseOtherEmail),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
