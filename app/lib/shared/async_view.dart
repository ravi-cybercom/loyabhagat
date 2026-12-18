import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';

/// Shows a spinner, an error with Retry, or the data.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    required this.value,
    required this.onRetry,
    required this.builder,
    super.key,
  });

  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    // hasValue, not a null check: some providers load a nullable value,
    // and null is a real answer there (for example "no registration yet").
    if (value.hasValue) return builder(value.value as T);
    if (value.hasError) {
      final l10n = AppLocalizations.of(context);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${value.error}', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.tonal(onPressed: onRetry, child: Text(l10n.retry)),
            ],
          ),
        ),
      );
    }
    return const Center(child: DelayedSpinner());
  }
}

/// A spinner that stays invisible for the first 300 ms, so a quick load
/// shows nothing at all instead of a flicker.
class DelayedSpinner extends StatelessWidget {
  const DelayedSpinner({super.key});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 450),
    curve: const Interval(2 / 3, 1),
    builder: (context, t, child) => Opacity(opacity: t, child: child),
    child: const CircularProgressIndicator(),
  );
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Six-digit code check used by email sign-in and the authenticator.
bool isSixDigitCode(String value) => RegExp(r'^\d{6}$').hasMatch(value.trim());

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
bool isValidEmail(String value) => _email.hasMatch(value.trim());
