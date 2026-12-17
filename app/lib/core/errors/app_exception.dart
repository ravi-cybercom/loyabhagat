/// An error with a message that is safe and useful to show the user.
///
/// Repositories turn backend errors into this so screens never depend on
/// Supabase types.
class AppException implements Exception {
  const AppException(this.message, {this.code});

  final String message;

  /// Postgres error code or HTTP status, when known (for example `42501`).
  final String? code;

  bool get isPermissionDenied => code == '42501' || code == '403';

  @override
  String toString() => message;
}
