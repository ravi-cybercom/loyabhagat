import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/requests/request_models.dart';

void main() {
  test('the time something was sent is the phone\'s own time', () {
    final r = SentRequest.fromJson(const {
      'id': 'r1',
      'request_type': 'profile_update',
      'status': 'pending',
      'proposed': <String, dynamic>{},
      'submitted_at': '2026-12-10T20:30:00Z',
    });
    expect(r.submittedAt.isUtc, isFalse);
    expect(r.submittedAt.toUtc(), DateTime.utc(2026, 12, 10, 20, 30));
  });
}
