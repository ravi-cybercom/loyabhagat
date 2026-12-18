import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'settings_models.dart';
import 'settings_repository.dart';
import 'supabase_settings_repository.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SupabaseSettingsRepository(Supabase.instance.client),
);

final appSettingsProvider = FutureProvider.autoDispose<AppSettings>(
  (ref) => ref.watch(settingsRepositoryProvider).settings(),
);

final consentTextsProvider = FutureProvider.autoDispose<List<ConsentText>>(
  (ref) => ref.watch(settingsRepositoryProvider).consentTexts(),
);
