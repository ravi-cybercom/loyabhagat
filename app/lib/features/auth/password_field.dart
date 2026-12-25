import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_exception.dart';
import '../../l10n/generated/app_localizations.dart';

const minPasswordLength = 8;

/// A password box with a button that shows what was typed.
class PasswordField extends StatefulWidget {
  const PasswordField({
    required this.controller,
    required this.label,
    required this.onSubmitted,
    this.isNew = false,
    this.helper,
    this.action = TextInputAction.done,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String? helper;

  /// A password being chosen, so the phone offers to make and save one,
  /// rather than one being typed in.
  final bool isNew;
  final TextInputAction action;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TextField(
      controller: widget.controller,
      obscureText: _hidden,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: [
        widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
      ],
      textInputAction: widget.action,
      onSubmitted: widget.onSubmitted == null
          ? null
          : (_) => widget.onSubmitted!(),
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.helper,
        suffixIcon: IconButton(
          tooltip: _hidden ? l10n.passwordShow : l10n.passwordHide,
          icon: Icon(
            _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    );
  }
}

/// What to tell the user when logging in or saving a password fails.
String authErrorText(AppLocalizations l10n, Object error) {
  if (error is! AppException) return '$error';
  return switch (error.code) {
    'invalid_credentials' => l10n.errorWrongLogin,
    'user_already_exists' || 'email_exists' => l10n.errorAccountExists,
    'email_not_confirmed' => l10n.errorEmailNotConfirmed,
    'over_email_send_rate_limit' => l10n.errorTooManyEmails,
    'over_request_rate_limit' => l10n.errorTooManyTries,
    'same_password' => l10n.errorSamePassword,
    AppException.offline => l10n.errorNoConnection,
    _ => '$error',
  };
}
