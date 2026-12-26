import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../../shared/layout.dart';
import '../../shared/theme_switch.dart';
import '../../shared/ui.dart';
import 'password_field.dart';
import 'status_screens.dart';

enum _Mode { logIn, create, forgot }

/// Log in with email and password, create an account, or ask for a link to
/// set a new password.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Mode _mode = _Mode.logIn;
  bool _busy = false;
  String? _error;

  /// Good news to show above the form, such as "we sent an email".
  String? _notice;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _show(_Mode mode, {String? notice}) => setState(() {
    _mode = mode;
    _error = null;
    _notice = notice;
    _password.clear();
  });

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final email = _email.text.trim().toLowerCase();
    final password = _password.text;
    final problem = switch (_mode) {
      _ when !isValidEmail(email) => l10n.errorInvalidEmail,
      _Mode.logIn when password.isEmpty => l10n.errorPasswordRequired,
      _Mode.create when password.length < minPasswordLength =>
        l10n.errorPasswordShort,
      _ => null,
    };
    setState(() {
      _error = problem;
      _notice = null;
      _busy = problem == null;
    });
    if (problem != null) return;

    final repo = ref.read(authRepositoryProvider);
    try {
      switch (_mode) {
        // Once signed in, the router leaves this screen.
        case _Mode.logIn:
          await repo.logIn(email: email, password: password);
          TextInput.finishAutofillContext();
        case _Mode.create:
          final signedIn = await repo.createAccount(
            email: email,
            password: password,
          );
          TextInput.finishAutofillContext();
          if (!signedIn && mounted) {
            _show(_Mode.logIn, notice: l10n.confirmEmailSent(email));
          }
        case _Mode.forgot:
          await repo.sendPasswordLink(email);
          if (mounted) {
            _show(_Mode.logIn, notice: l10n.passwordLinkSent(email));
          }
      }
    } catch (e) {
      if (mounted) setState(() => _error = authErrorText(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (subtitle, button) = switch (_mode) {
      _Mode.logIn => (l10n.signInSubtitle, l10n.logIn),
      _Mode.create => (l10n.createAccountSubtitle, l10n.createAccount),
      _Mode.forgot => (l10n.forgotPasswordTitle, l10n.forgotPasswordSend),
    };

    final wide = isWide(context);
    final form = SafeArea(
      child: Stack(
        children: [
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!wide) ...[
                        const Center(child: BrandMark()),
                        const SizedBox(height: 16),
                      ],
                      Text(
                        // The panel beside the form has the name.
                        wide ? button : l10n.appTitle,
                        textAlign: wide ? TextAlign.start : TextAlign.center,
                        style: theme.textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        subtitle,
                        textAlign: wide ? TextAlign.start : TextAlign.center,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 32),
                      if (_error != null) ...[
                        FormError(_error!, key: const Key('sign-in-error')),
                        const SizedBox(height: 16),
                      ] else if (_notice != null) ...[
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _notice!,
                            key: const Key('sign-in-notice'),
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                        const SizedBox(height: 24),
                      ] else if (_mode == _Mode.logIn &&
                          ref.watch(signInLinkFailedProvider)) ...[
                        FormError(
                          l10n.signInLinkFailed,
                          key: const Key('sign-in-link-failed'),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (_mode == _Mode.forgot) ...[
                        Text(l10n.forgotPasswordHelp),
                        const SizedBox(height: 16),
                      ],
                      TextField(
                        key: const Key('email'),
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        autofillHints: const [
                          AutofillHints.username,
                          AutofillHints.email,
                        ],
                        textInputAction: _mode == _Mode.forgot
                            ? TextInputAction.send
                            : TextInputAction.next,
                        onSubmitted: _mode == _Mode.forgot && !_busy
                            ? (_) => _submit()
                            : null,
                        decoration: InputDecoration(
                          labelText: l10n.signInEmailLabel,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_mode != _Mode.forgot) ...[
                        PasswordField(
                          key: const Key('password'),
                          controller: _password,
                          label: l10n.signInPasswordLabel,
                          helper: _mode == _Mode.create
                              ? l10n.passwordHint
                              : null,
                          isNew: _mode == _Mode.create,
                          onSubmitted: _busy ? null : _submit,
                        ),
                        if (_mode == _Mode.logIn)
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton(
                              key: const Key('forgot-password'),
                              onPressed: _busy
                                  ? null
                                  : () => _show(_Mode.forgot),
                              child: Text(l10n.forgotPassword),
                            ),
                          )
                        else
                          const SizedBox(height: 16),
                      ],
                      FilledButton(
                        key: const Key('submit'),
                        onPressed: _busy ? null : _submit,
                        child: _busy ? const ButtonSpinner() : Text(button),
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        key: const Key('switch-mode'),
                        onPressed: _busy
                            ? null
                            : () => _show(
                                _mode == _Mode.logIn
                                    ? _Mode.create
                                    : _Mode.logIn,
                              ),
                        child: Text(switch (_mode) {
                          _Mode.logIn => l10n.signInNoAccount,
                          _Mode.create => l10n.signInHaveAccount,
                          _Mode.forgot => l10n.backToLogIn,
                        }),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const PositionedDirectional(top: 8, end: 8, child: ThemeButton()),
        ],
      ),
    );
    return Scaffold(
      body: wide
          ? Row(
              children: [
                const Expanded(flex: 5, child: _BrandPanel()),
                Expanded(flex: 6, child: form),
              ],
            )
          : form,
    );
  }
}

/// What the site is for, beside the form on a computer.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    const ink = Color(0xFFFFFFFF);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFA34500), Color(0xFF5E2700)],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          const PositionedDirectional(
            end: -60,
            bottom: -60,
            child: ExcludeSemantics(
              child: Icon(
                Icons.location_on,
                size: 380,
                color: Color(0x12FFFFFF),
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(48),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.location_on, size: 44, color: ink),
                    const SizedBox(height: 24),
                    Text(
                      l10n.appTitle,
                      style: text.displayLarge!.copyWith(
                        color: ink,
                        fontSize: 44,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.signInWelcome,
                      style: text.titleLarge!.copyWith(color: ink),
                    ),
                    const SizedBox(height: 32),
                    for (final (icon, line) in [
                      (Icons.people_outline, l10n.signInPointPeople),
                      (Icons.map_outlined, l10n.signInPointMap),
                      (Icons.lock_outline, l10n.signInPointAccess),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(
                          children: [
                            Icon(icon, size: 22, color: ink),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                line,
                                style: text.bodyLarge!.copyWith(color: ink),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
