/// An error with a message that is safe and useful to show the user.
///
/// Repositories turn backend errors into this so screens never depend on
/// Supabase types.
class AppException implements Exception {
  const AppException(this.message, {this.code});

  /// [code] when the server could not be reached.
  static const offline = 'offline';

  final String message;

  /// Postgres error code or HTTP status, when known (for example `42501`).
  final String? code;

  bool get isPermissionDenied => code == '42501' || code == '403';

  /// The database is older than this app: a function the app calls is not
  /// there yet (Deploy Supabase has not run). PostgREST's own message names
  /// the function, which helps nobody using the app.
  bool get isDatabaseBehind => code == 'PGRST202';

  @override
  String toString() => isDatabaseBehind
      ? 'This needs a database update that has not been done yet, so nothing '
            'was saved. Ask the admin to update the database, then try again.'
      : message;
}
