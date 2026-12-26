import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/generated/app_localizations.dart';
import 'async_view.dart';

/// Opens [uri] in another app (phone, WhatsApp, email, maps). Says so when
/// nothing on the phone can open it, instead of a button that does nothing.
Future<void> openOutside(BuildContext context, Uri uri) async {
  final message = AppLocalizations.of(context).cannotOpen;
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object {
    opened = false;
  }
  if (!opened && context.mounted) showMessage(context, message);
}

Future<void> callNumber(BuildContext context, String e164) =>
    openOutside(context, Uri(scheme: 'tel', path: e164));

Future<void> openWhatsapp(BuildContext context, String e164) => openOutside(
  context,
  Uri.https('wa.me', '/${e164.replaceAll(RegExp(r'\D'), '')}'),
);

Future<void> writeEmail(BuildContext context, String address) =>
    openOutside(context, Uri(scheme: 'mailto', path: address));
