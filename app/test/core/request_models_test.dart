import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/requests/request_models.dart';

void main() {
  group('RequestStatus and RequestType', () {
    test('read the server codes', () {
      expect(
        RequestStatus.fromCode('needs_correction'),
        RequestStatus.needsCorrection,
      );
      expect(RequestStatus.fromCode('withdrawn').isOpen, isFalse);
      expect(RequestStatus.needsCorrection.isOpen, isTrue);
      expect(RequestType.fromCode('family_link'), RequestType.familyLink);
    });
  });

  group('RegistrationInput.toJson', () {
    test('sends the filled fields, trimmed, and leaves out empty ones', () {
      final json = RegistrationInput(
        firstName: ' Bhavesh ',
        surname: 'Patel',
        gender: 'male',
        mobile: '98250 33333',
        email: '  ',
        geoUnitId: 'amd',
        ownership: 'rented',
        consentVersion: '2026-12-v1',
        dateOfBirth: DateTime(1990, 4, 5),
        fullAddress: '12 Shanti Nagar',
        landmark: '',
      ).toJson();
      expect(json, {
        'first_name': 'Bhavesh',
        'surname': 'Patel',
        'gender': 'male',
        'date_of_birth': '1990-04-05',
        'contacts': [
          {'type': 'mobile', 'value': '98250 33333', 'is_primary': true},
        ],
        'address': {
          'house_ownership': 'rented',
          'full_address': '12 Shanti Nagar',
        },
      });
    });

    test('adds the email as a second contact', () {
      final json = const RegistrationInput(
        firstName: 'A',
        surname: 'B',
        gender: 'female',
        mobile: '9825033333',
        email: 'a@example.com',
        geoUnitId: 'amd',
        ownership: 'owned',
        consentVersion: 'v',
        familyNote: 'my father Ramesh',
      ).toJson();
      expect((json['contacts'] as List).last, {
        'type': 'email',
        'value': 'a@example.com',
      });
      expect(json['family_note'], 'my father Ramesh');
    });
  });

  group('RegistrationApproval.toJson', () {
    test('always confirms the duplicate check', () {
      expect(const RegistrationApproval(branchId: 'b1').toJson(), {
        'duplicates_checked': true,
        'branch_id': 'b1',
      });
    });
    test('links a record and a relative', () {
      expect(
        const RegistrationApproval(
          linkDevoteeId: 'd1',
          relativeId: 'r1',
          relationshipTypeId: 't1',
          note: '  ',
        ).toJson(),
        {
          'duplicates_checked': true,
          'devotee_id': 'd1',
          'relative_id': 'r1',
          'relationship_type_id': 't1',
        },
      );
    });
  });

  group('fromJson', () {
    test('SentRequest reads a family link', () {
      final r = SentRequest.fromJson({
        'id': 'cr-1',
        'request_type': 'family_link',
        'status': 'needs_correction',
        'proposed': {'relative_name': 'Kokila Patel'},
        'submitted_at': '2026-12-10T05:00:00Z',
        'reviewed_at': '2026-12-11T05:00:00Z',
        'review_note': 'Add her mobile',
        'relationship': {'code': 'mother', 'label_en': 'Mother'},
      });
      expect(r.type, RequestType.familyLink);
      expect(r.status, RequestStatus.needsCorrection);
      expect(r.reviewNote, 'Add her mobile');
      expect(r.reviewedAt, DateTime.utc(2026, 12, 11, 5).toLocal());
      expect(r.relationship!.label('en'), 'Mother');
    });

    test('SentRequest builds the full name from the proposal', () {
      final r = SentRequest.fromJson({
        'id': 'r',
        'request_type': 'registration',
        'status': 'pending',
        'proposed': {'first_name': 'Bhavesh', 'surname': 'Patel'},
        'submitted_at': '2026-12-10T05:00:00Z',
      });
      expect(r.fullName(), 'Bhavesh Patel');
    });

    test('RegistrationDetail reads matches and the outside count', () {
      final d = RegistrationDetail.fromJson({
        'id': 'r',
        'request_type': 'registration',
        'status': 'pending',
        'proposed': <String, dynamic>{},
        'submitted_at': '2026-12-10T05:00:00Z',
        'email': 'a@example.com',
        'matches': [
          {
            'id': 'm1',
            'devotee_code': 'LB-1',
            'full_name': 'Bhavesh Patel',
            'has_sign_in': true,
            'reasons': ['phone', 'name'],
          },
        ],
        'outside_matches': 2,
        'can_review': true,
      });
      expect(d.matches.single.hasSignIn, isTrue);
      expect(d.matches.single.reasons, ['phone', 'name']);
      expect(d.outsideMatches, 2);
      expect(d.canReview, isTrue);
    });

    test('ChangeRequestDetail reads the field changes', () {
      final d = ChangeRequestDetail.fromJson({
        'id': 'c',
        'request_type': 'profile_update',
        'status': 'pending',
        'proposed': {'occupation': 'Teacher'},
        'submitted_at': '2026-12-10T05:00:00Z',
        'devotee': {'id': 'd1', 'devotee_code': 'LB-1', 'full_name': 'X'},
        'changes': [
          {'field': 'occupation', 'old': 'Clerk', 'new': 'Teacher'},
        ],
      });
      expect(d.changes.single.oldValue, 'Clerk');
      expect(d.changes.single.newValue, 'Teacher');
      expect(d.devotee.id, 'd1');
      expect(d.canReview, isFalse);
    });

    test('ReviewCounts defaults to zero', () {
      final c = ReviewCounts.fromJson(const {'registrations': 3});
      expect(c.registrations, 3);
      expect(c.changes, 0);
    });
  });
}
