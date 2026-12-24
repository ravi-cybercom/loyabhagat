import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// Settings only the website needs. Call before the app starts; does nothing
/// on a phone.
void configureForWeb() {
  if (!kIsWeb) return;
  // Every opened screen gets its own address, so the browser's Back button
  // and refresh work on it.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  // The map library is served with the site (scripts/build-web.sh copies it
  // in), so no other server can change the code that runs on this page.
  MapLibreMap.webLibrarySource = MapLibreJsSource.urls(
    scriptUrl: Uri.base.resolve('maplibre/maplibre-gl.mjs').toString(),
    styleUrl: Uri.base.resolve('maplibre/maplibre-gl.css').toString(),
  );
}
