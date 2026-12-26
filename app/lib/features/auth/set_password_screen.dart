import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/ui.dart';
import 'password_field.dart';

/// Choose a password: after a "Forgot password?" link, or from the menu.
class SetPasswordScreen extends ConsumerStatefulWidget {
  const SetPasswordScreen({this.fromMenu = false, super.key});

  final bool fromMenu;

  @override
  ConsumerState<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends ConsumerState<SetPasswordScreen> {
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    if (_password.text.length < minPasswordLength) {
      setState(() => _error = l10n.errorPasswordShort);
      return;
    }
    if (_password.text != _repeat.text) {
      setState(() => _error = l10n.errorPasswordMismatch);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    // After a link the router leaves this screen by itself once it is saved.
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(authRepositoryProvider).setPassword(_password.text);
      TextInput.finishAutofillContext();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.passwordSaved)));
      if (mounted && widget.fromMenu) context.go('/menu');
    } catch (e) {
      if (mounted) setState(() => _error = authErrorText(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.fromMenu ? l10n.passwordChange : l10n.forgotPasswordTitle,
        ),
        actions: [
          if (!widget.fromMenu)
            TextButton(
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              child: Text(l10n.signOut),
            ),
        ],
      ),
      body: AutofillGroup(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(l10n.passwordChoose),
            const SizedBox(height: 16),
            if (_error != null) ...[
              FormError(_error!),
              const SizedBox(height: 16),
            ],
            PasswordField(
              key: const Key('new-password'),
              controller: _password,
              label: l10n.passwordNew,
              helper: l10n.passwordHint,
              isNew: true,
              action: TextInputAction.next,
              onSubmitted: null,
            ),
            const SizedBox(height: 16),
            PasswordField(
              key: const Key('repeat-password'),
              controller: _repeat,
              label: l10n.passwordRepeat,
              isNew: true,
              onSubmitted: _busy ? null : _save,
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('save-password'),
              onPressed: _busy ? null : _save,
              child: _busy ? const ButtonSpinner() : Text(l10n.passwordSave),
            ),
          ],
        ),
      ),
    );
  }
}
