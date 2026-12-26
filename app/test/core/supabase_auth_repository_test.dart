import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:loya_bhagat/core/auth/supabase_auth_repository.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _user = {
  'id': 'u1',
  'aud': 'authenticated',
  'email': 'a@b.org',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'created_at': '2026-12-25T00:00:00Z',
};

String _jwt() {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}'
      '.${part({'sub': 'u1', 'exp': 4102444800})}.c2ln';
}

SupabaseClient _client(
  Future<http.Response> Function(http.Request request) answer,
) => SupabaseClient(
  'http://localhost',
  'key',
  httpClient: MockClient(answer),
  authOptions: const AuthClientOptions(
    autoRefreshToken: false,
    authFlowType: AuthFlowType.implicit,
  ),
);

http.Response _json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  test('a password link asks for a new password until it is saved', () async {
    final client = _client((request) async {
      if (request.method == 'PUT') {
        expect(jsonDecode(request.body), containsPair('password', 'long one'));
      }
      return _json(200, _user);
    });
    addTearDown(client.dispose);
    final repo = SupabaseAuthRepository(client);
    final choosing = <bool>[];
    final sub = repo.authChanges().listen(
      (s) => choosing.add(s.choosingPassword),
    );
    addTearDown(sub.cancel);

    await client.auth.getSessionFromUrl(
      Uri.parse(
        'org.loyabhagat.app://login-callback#access_token=${_jwt()}'
        '&refresh_token=r&expires_in=3600&token_type=bearer&type=recovery',
      ),
    );
    await pumpEventQueue();
    expect(choosing.last, isTrue);

    await repo.setPassword('long one');
    await pumpEventQueue();
    expect(choosing.last, isFalse);

    // Listening again replays the past events; the end state is the same.
    final again = <bool>[];
    final second = repo.authChanges().listen(
      (s) => again.add(s.choosingPassword),
    );
    addTearDown(second.cancel);
    await pumpEventQueue();
    expect(again.last, isFalse);
  });

  test('a new account that needs its email confirmed is not signed in', () {
    final client = _client((_) async => _json(200, _user));
    addTearDown(client.dispose);
    expect(
      SupabaseAuthRepository(client)
          .createAccount(email: 'a@b.org', password: 'long one'),
      completion(isFalse),
    );
  });

  test('a wrong password keeps its error code', () {
    final client = _client(
      (_) async => _json(400, {
        'error_code': 'invalid_credentials',
        'msg': 'Invalid login credentials',
      }),
    );
    addTearDown(client.dispose);
    expect(
      SupabaseAuthRepository(client).logIn(email: 'a@b.org', password: 'x'),
      throwsA(
        isA<AppException>().having(
          (e) => e.code,
          'code',
          'invalid_credentials',
        ),
      ),
    );
  });
}
