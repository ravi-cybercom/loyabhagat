import '../../l10n/generated/app_localizations.dart';

/// A role by its name in the app's language; [name] is what the server calls
/// it, used for roles made here.
String roleName(AppLocalizations l10n, String code, [String? name]) =>
    l10n.roleLabel(code, name ?? _words(code));

/// What a permission lets someone do; the server's own description covers
/// permissions newer than this build.
String permissionName(
  AppLocalizations l10n,
  String code, [
  String? description,
]) => l10n.permissionLabel(
  code.replaceAll('.', '_'),
  description ?? _words(code.replaceAll('.', ' ')),
);

String permissionModuleName(AppLocalizations l10n, String module) =>
    l10n.permissionModule(module, _words(module));

String _words(String code) {
  final words = code.replaceAll('_', ' ').trim();
  return words.isEmpty ? code : words[0].toUpperCase() + words.substring(1);
}
