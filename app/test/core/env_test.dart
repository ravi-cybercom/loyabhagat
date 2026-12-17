import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/config/env.dart';

void main() {
  test('env without URL or key is not configured', () {
    const env = AppEnv(
      environment: 'dev',
      supabaseUrl: '',
      supabasePublishableKey: '',
    );
    expect(env.isConfigured, isFalse);
  });

  test('env with URL and key is configured', () {
    const env = AppEnv(
      environment: 'prod',
      supabaseUrl: 'https://example.supabase.co',
      supabasePublishableKey: 'sb_publishable_example',
    );
    expect(env.isConfigured, isTrue);
    expect(env.isProduction, isTrue);
  });
}
