import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/requests/request_models.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_family.dart';
import '../support/fakes.dart';
import '../support/fake_requests.dart';
import '../support/pump.dart';

const _devotee = {
  Permission.selfRead,
  Permission.selfRequestChange,
  Permission.selfFamilyRead,
};

const _reviewer = {
  Permission.devoteeRead,
  Permission.registrationReview,
  Permission.changeRequestReview,
};

/// Lists build lazily, so scroll down until [target] is built.
Future<void> _reveal(WidgetTester tester, Finder target) async {
  final list = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  // Look further down first, then back up.
  for (final dy in const [-300.0, 300.0]) {
    for (var i = 0; i < 30 && target.evaluate().isEmpty; i++) {
      await tester.drag(list.first, Offset(0, dy));
      await tester.pumpAndSettle();
    }
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  await _reveal(tester, target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  final target = find.byKey(Key(key));
  await _reveal(tester, target);
  await tester.enterText(target, text);
  await tester.pump();
}

SentRequest _sent({
  String id = 'reg-1',
  RequestType type = RequestType.registration,
  RequestStatus status = RequestStatus.pending,
  Map<String, dynamic> proposed = const {},
  String? note,
}) => SentRequest(
  id: id,
  type: type,
  status: status,
  proposed: proposed,
  submittedAt: DateTime(2026, 12, 10),
  reviewNote: note,
  geoUnitId: type == RequestType.registration ? 'amd' : null,
  place: type == RequestType.registration ? 'Ahmedabad, Gujarat, India' : null,
);

MyProfile _profile() => MyProfile.fromJson({
  'devotee': {
    'id': 'd1',
    'devotee_code': 'LB-000123',
    'full_name': 'Bhavesh Patel',
    'occupation': 'Clerk',
    'contacts': [
      {'type': 'mobile', 'value': '+919825033333', 'is_primary': true},
    ],
    'branch': {'branch_id': 'b-amd', 'name': 'Ahmedabad Branch'},
  },
  'addresses': [
    {
      'address_type': 'current_residential',
      'place': 'Ahmedabad, Gujarat, India',
      'full_address': '12 Shanti Nagar',
    },
  ],
  'families': [
    {'id': 'f1', 'family_code': 'FAM-00001', 'name': 'Patel family'},
  ],
});

MatchRow _match(String id, String name, {List<String> reasons = const []}) =>
    MatchRow(
      id: id,
      devoteeCode: 'LB-$id',
      fullName: name,
      hasSignIn: false,
      reasons: reasons,
    );

void main() {
  group('Registration (REG-01, REG-02)', () {
    testWidgets('someone with no access fills in and sends the form', (
      tester,
    ) async {
      final requests = FakeRequestRepository();
      await pumpSignedIn(tester, const {}, requests: requests);

      expect(find.text('Join as a devotee'), findsOneWidget);
      await _tapKey(tester, 'reg-start');
      expect(find.text('Registration'), findsWidgets);

      // Sending an empty form shows what is missing.
      await _tapKey(tester, 'reg-submit');
      expect(find.text('Required'), findsWidgets);

      await _enter(tester, 'reg-first', 'Bhavesh');
      await _enter(tester, 'reg-surname', 'Patel');
      await _tapKey(tester, 'reg-gender');
      await tester.tap(find.text('Male'));
      await tester.pumpAndSettle();
      await _enter(tester, 'reg-mobile', '98250 33333');
      await _tapKey(tester, 'reg-place');
      await tester.enterText(find.byKey(const Key('geo-search')), 'Ahmed');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('geo-hit-amd')));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'reg-ownership');
      await tester.tap(find.text('Rented').last);
      await tester.pumpAndSettle();
      await _enter(tester, 'reg-address', '12 Shanti Nagar');

      // Consent is required.
      await _tapKey(tester, 'reg-submit');
      expect(find.byKey(const Key('reg-error')), findsOneWidget);
      expect(
        find.text('Please agree before sending the form.'),
        findsOneWidget,
      );

      await _tapKey(tester, 'reg-consent');
      await _tapKey(tester, 'reg-submit');
      expect(requests.calls, ['register:amd:null']);
      final sent = requests.lastRegistration!.toJson();
      expect(sent['first_name'], 'Bhavesh');
      expect(sent['gender'], 'male');
      expect(sent['contacts'], [
        {'type': 'mobile', 'value': '98250 33333', 'is_primary': true},
      ]);
      expect(sent['address'], {
        'house_ownership': 'rented',
        'full_address': '12 Shanti Nagar',
      });
      expect(requests.lastRegistration!.consentVersion, isNotEmpty);

      // Back on Home, the status shows.
      expect(find.byKey(const Key('reg-status')), findsOneWidget);
      expect(
        find.text('Your registration is waiting for approval.'),
        findsOneWidget,
      );
    });

    testWidgets('a registration sent back shows the note and opens filled in', (
      tester,
    ) async {
      final requests = FakeRequestRepository(
        registration: _sent(
          status: RequestStatus.needsCorrection,
          note: 'Please add your father’s name',
          proposed: {
            'first_name': 'Bhavesh',
            'surname': 'Patel',
            'gender': 'male',
            'contacts': [
              {'type': 'mobile', 'value': '+919825033333', 'is_primary': true},
            ],
            'address': {'house_ownership': 'rented'},
          },
        ),
      );
      await pumpSignedIn(tester, const {}, requests: requests);

      expect(
        find.text('The office asked you to correct your registration.'),
        findsOneWidget,
      );
      expect(
        find.text('Message from the office: Please add your father’s name'),
        findsOneWidget,
      );
      await _tapKey(tester, 'reg-edit');
      expect(find.widgetWithText(TextFormField, 'Bhavesh'), findsOneWidget);
      await _enter(tester, 'reg-father', 'Ramesh');
      await _tapKey(tester, 'reg-consent');
      await _tapKey(tester, 'reg-submit');
      expect(requests.calls, ['register:amd:null']);
      expect(requests.lastRegistration!.toJson()['father_name'], 'Ramesh');
    });

    testWidgets('a waiting registration can be withdrawn', (tester) async {
      final requests = FakeRequestRepository(registration: _sent());
      await pumpSignedIn(tester, const {}, requests: requests);

      await _tapKey(tester, 'reg-withdraw');
      await _tapKey(tester, 'reg-withdraw-confirm');
      expect(requests.calls, ['withdraw-registration']);
      expect(find.text('You withdrew your registration.'), findsOneWidget);
      expect(find.byKey(const Key('reg-new')), findsOneWidget);
    });

    testWidgets('staff are sent away from the registration form', (
      tester,
    ) async {
      await pumpSignedIn(tester, _reviewer);
      expect(find.byKey(const Key('reg-start')), findsNothing);
      expect(find.byKey(const Key('home-body')), findsOneWidget);
    });
  });

  group('Devotee home and changes (REG-05)', () {
    testWidgets('a devotee sees their record and requests', (tester) async {
      final requests = FakeRequestRepository(
        profile: _profile(),
        mine: [
          _sent(
            id: 'cr-1',
            type: RequestType.profileUpdate,
            proposed: {'occupation': 'Teacher'},
          ),
          _sent(
            id: 'cr-2',
            type: RequestType.profileUpdate,
            status: RequestStatus.rejected,
            proposed: {'education': 'B.Ed'},
            note: 'We could not check this',
          ),
        ],
      );
      await pumpSignedIn(
        tester,
        _devotee,
        requests: requests,
        profile: profileWith(permissions: _devotee, devoteeId: 'd1'),
      );

      expect(find.byKey(const Key('self-card')), findsOneWidget);
      expect(find.text('Bhavesh Patel'), findsOneWidget);
      expect(find.text('LB-000123'), findsOneWidget);
      expect(
        find.text('12 Shanti Nagar, Ahmedabad, Gujarat, India'),
        findsOneWidget,
      );
      expect(find.text('Waiting'), findsOneWidget);
      expect(find.text('Not approved'), findsOneWidget);
      expect(
        find.text('Message from the office: We could not check this'),
        findsOneWidget,
      );

      await _tapKey(tester, 'my-request-withdraw-cr-1');
      expect(requests.calls, isEmpty);
      await _tapKey(tester, 'reg-withdraw-confirm');
      expect(requests.calls, ['withdraw:cr-1']);
      expect(find.text('Withdrawn'), findsOneWidget);
    });

    testWidgets('a change request sends only what changed', (tester) async {
      final requests = FakeRequestRepository(profile: _profile());
      await pumpSignedIn(
        tester,
        _devotee,
        requests: requests,
        profile: profileWith(permissions: _devotee, devoteeId: 'd1'),
      );

      await _tapKey(tester, 'self-request-change');
      await _tapKey(tester, 'change-submit');
      expect(find.text('Fill in at least one change.'), findsOneWidget);

      await _enter(tester, 'change-occupation', 'Teacher');
      await _tapKey(tester, 'change-moved');
      await _tapKey(tester, 'change-submit');
      expect(find.text('Choose the place'), findsOneWidget);
      expect(requests.calls, isEmpty);

      await _tapKey(tester, 'change-place');
      await tester.enterText(find.byKey(const Key('geo-search')), 'Surat');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('geo-hit-srt')));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'change-ownership');
      await tester.tap(find.text('Owned').last);
      await tester.pumpAndSettle();
      await _enter(tester, 'change-address', '7 Lake View');
      await _tapKey(tester, 'change-submit');

      expect(requests.lastChange, {
        'occupation': 'Teacher',
        'home_address': {
          'geo_unit_id': 'srt',
          'house_ownership': 'owned',
          'full_address': '7 Lake View',
        },
      });
      expect(requests.calls.single, startsWith('submit:profile_update:'));
    });

    testWidgets('a changed mobile sends the whole new contact list', (
      tester,
    ) async {
      final requests = FakeRequestRepository(profile: _profile());
      await pumpSignedIn(
        tester,
        _devotee,
        requests: requests,
        profile: profileWith(permissions: _devotee, devoteeId: 'd1'),
      );
      await _tapKey(tester, 'self-request-change');
      await _enter(tester, 'change-mobile', '+91 98790 55555');
      await _enter(tester, 'change-email', 'bhavesh@example.com');
      await _tapKey(tester, 'change-submit');
      expect(requests.lastChange, {
        'contacts': [
          {'type': 'mobile', 'value': '+919879055555', 'is_primary': true},
          {'type': 'email', 'value': 'bhavesh@example.com'},
        ],
      });
    });

    testWidgets('a change sent back is corrected in place', (tester) async {
      final requests = FakeRequestRepository(
        profile: _profile(),
        mine: [
          _sent(
            id: 'cr-3',
            type: RequestType.profileUpdate,
            status: RequestStatus.needsCorrection,
            proposed: {'occupation': 'Teachr'},
            note: 'Check the spelling',
          ),
        ],
      );
      await pumpSignedIn(
        tester,
        _devotee,
        requests: requests,
        profile: profileWith(permissions: _devotee, devoteeId: 'd1'),
      );
      await _tapKey(tester, 'my-request-fix-cr-3');
      expect(find.widgetWithText(TextField, 'Teachr'), findsOneWidget);
      await _enter(tester, 'change-occupation', 'Teacher');
      await _tapKey(tester, 'change-submit');
      expect(requests.calls, ['resubmit:cr-3:{"occupation":"Teacher"}']);
    });
  });

  group('My Family (FAM-07)', () {
    testWidgets('shows verified relatives without contact details', (
      tester,
    ) async {
      final requests = FakeRequestRepository(
        profile: _profile(),
        family: MyFamily.fromJson({
          'relatives': [
            {
              'id': 'r1',
              'full_name': 'Ramesh Patel',
              'gender': 'male',
              'age': 64,
              'life_status': 'alive',
              'branch_name': 'Ahmedabad Branch',
              'relationship': {'code': 'father', 'label_en': 'Father'},
            },
          ],
          'families': [
            {'id': 'f1', 'family_code': 'FAM-00001', 'name': 'Patel family'},
          ],
          'pending_links': [
            {
              'id': 'cr-9',
              'request_type': 'family_link',
              'status': 'pending',
              'proposed': {'relative_name': 'Kokila Patel'},
              'submitted_at': '2026-12-10T00:00:00Z',
              'relationship': {'code': 'mother', 'label_en': 'Mother'},
            },
          ],
        }),
      );
      await pumpSignedIn(
        tester,
        _devotee,
        requests: requests,
        family: FakeFamilyRepository(),
        profile: profileWith(permissions: _devotee, devoteeId: 'd1'),
      );
      await tester.tap(find.text('My family'));
      await tester.pumpAndSettle();

      expect(find.text('Ramesh Patel'), findsOneWidget);
      expect(find.textContaining('Father, Male, 64 yrs'), findsOneWidget);
      expect(find.text('Ahmedabad Branch'), findsOneWidget);
      expect(find.text('Kokila Patel'), findsOneWidget);
      expect(find.text('Waiting for the office to check'), findsOneWidget);

      await _tapKey(tester, 'my-family-link');
      await _tapKey(tester, 'link-send');
      expect(find.text('Choose how you are related.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('link-type')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Brother').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('link-name')),
        'Mahesh Patel',
      );
      await _tapKey(tester, 'link-send');
      expect(requests.calls, [
        'submit:family_link:{"relationship_type_id":"brother","relative_name":"Mahesh Patel"}',
      ]);
    });

    testWidgets('a devotee with no links sees a short explanation', (
      tester,
    ) async {
      final requests = FakeRequestRepository(
        profile: _profile(),
        family: const MyFamily(relatives: [], families: [], pendingLinks: []),
      );
      await pumpSignedIn(
        tester,
        _devotee,
        requests: requests,
        profile: profileWith(permissions: _devotee, devoteeId: 'd1'),
      );
      await tester.tap(find.text('My family'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('my-family-empty')), findsOneWidget);
    });
  });

  group('Review (REG-03, REG-04, REG-06)', () {
    RegistrationDetail detail({List<MatchRow> matches = const []}) =>
        RegistrationDetail(
          request: _sent(
            proposed: {
              'first_name': 'Bhavesh',
              'surname': 'Patel',
              'gender': 'male',
              'contacts': [
                {'type': 'mobile', 'value': '+919825033333'},
              ],
              'address': {
                'house_ownership': 'rented',
                'full_address': '12 Shanti Nagar',
              },
              'family_note': 'My father is Ramesh',
            },
          ),
          email: 'bhavesh@example.com',
          consentVersion: '2026-12-v1',
          matches: matches,
          outsideMatches: 1,
          canReview: true,
        );

    FakeRequestRepository reviewRepo({List<MatchRow> matches = const []}) =>
        FakeRequestRepository(
          counts: const ReviewCounts(registrations: 1, changes: 2),
          registrationRows: [
            RegistrationRow(
              id: 'reg-1',
              fullName: 'Bhavesh Patel',
              status: RequestStatus.pending,
              submittedAt: DateTime(2026, 12, 10),
              place: 'Ahmedabad, Gujarat, India',
              mobile: '+919825033333',
            ),
          ],
          registrationDetails: {'reg-1': detail(matches: matches)},
        );

    testWidgets('a reviewer approves a new registration', (tester) async {
      final requests = reviewRepo(
        matches: [
          _match('m1', 'Bhavesh Patel', reasons: ['name']),
        ],
      );
      await pumpSignedIn(tester, _reviewer, requests: requests);
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('menu-registrations')), findsOneWidget);
      expect(find.byKey(const Key('menu-change-requests')), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      await _tapKey(tester, 'menu-registrations');
      await _tapKey(tester, 'registration-reg-1');
      final note = find.text('Note from the applicant: My father is Ramesh');
      await _reveal(tester, note);
      expect(note, findsOneWidget);
      await _reveal(tester, find.byKey(const Key('review-outside')));
      expect(find.byKey(const Key('review-outside')), findsOneWidget);
      expect(find.textContaining('Similar name'), findsOneWidget);

      await _tapKey(tester, 'review-approve');
      expect(
        find.text('Confirm that you checked the possible duplicates.'),
        findsOneWidget,
      );
      await _tapKey(tester, 'review-checked');
      await _tapKey(tester, 'review-approve');
      expect(find.text('Choose a branch'), findsNothing);
      expect(find.byKey(const Key('review-error')), findsOneWidget);

      await _tapKey(tester, 'review-branch');
      await tester.tap(find.text('Ahmedabad Branch').last);
      await tester.pumpAndSettle();
      await _tapKey(tester, 'review-approve');
      expect(requests.calls, [
        'approve-registration:reg-1:{"duplicates_checked":true,"branch_id":"b-amd"}',
      ]);
      expect(find.text('Approved.'), findsOneWidget);
    });

    testWidgets('a reviewer links a registration to an existing record', (
      tester,
    ) async {
      final requests = reviewRepo(
        matches: [
          _match('m1', 'Bhavesh Patel', reasons: ['phone']),
        ],
      );
      await pumpSignedIn(tester, _reviewer, requests: requests);
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'menu-registrations');
      await _tapKey(tester, 'registration-reg-1');
      await _tapKey(tester, 'match-m1');
      expect(find.byKey(const Key('review-branch')), findsNothing);
      await _tapKey(tester, 'review-checked');
      await _tapKey(tester, 'review-approve');
      expect(requests.calls, [
        'approve-registration:reg-1:{"duplicates_checked":true,"devotee_id":"m1"}',
      ]);
    });

    testWidgets('a reviewer asks for a correction with a note', (tester) async {
      final requests = reviewRepo();
      await pumpSignedIn(tester, _reviewer, requests: requests);
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'menu-registrations');
      await _tapKey(tester, 'registration-reg-1');
      await _tapKey(tester, 'review-correct');
      await _tapKey(tester, 'review-note-send');
      expect(find.text('Write a message.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('review-note')),
        'Please add your father’s name',
      );
      await _tapKey(tester, 'review-note-send');
      expect(requests.calls, [
        'correct-registration:reg-1:Please add your father’s name',
      ]);
    });

    testWidgets('a profile change shows old and new values', (tester) async {
      final requests = FakeRequestRepository(
        changeRows: [
          ChangeRequestRow(
            id: 'cr-1',
            type: RequestType.profileUpdate,
            devoteeId: 'd1',
            devoteeCode: 'LB-000123',
            fullName: 'Bhavesh Patel',
            status: RequestStatus.pending,
            submittedAt: DateTime(2026, 12, 10),
          ),
        ],
        changeDetails: {
          'cr-1': ChangeRequestDetail(
            request: _sent(
              id: 'cr-1',
              type: RequestType.profileUpdate,
              proposed: {'occupation': 'Teacher', 'note': 'New job'},
            ),
            devotee: _match('d1', 'Bhavesh Patel'),
            changes: const [
              FieldChange(
                field: 'occupation',
                oldValue: 'Clerk',
                newValue: 'Teacher',
              ),
            ],
            matches: const [],
            canReview: true,
          ),
        },
      );
      await pumpSignedIn(tester, _reviewer, requests: requests);
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'menu-change-requests');
      await _tapKey(tester, 'change-request-cr-1');
      expect(find.byKey(const Key('change-field-occupation')), findsOneWidget);
      expect(find.text('Now: Clerk'), findsOneWidget);
      expect(find.text('Asked for: Teacher'), findsOneWidget);
      expect(find.text('Note from the applicant: New job'), findsOneWidget);
      await _tapKey(tester, 'review-approve');
      expect(requests.calls, ['approve-change:cr-1:null']);
    });

    testWidgets('a family link needs the relative to be chosen', (
      tester,
    ) async {
      final requests = FakeRequestRepository(
        changeRows: [
          ChangeRequestRow(
            id: 'cr-2',
            type: RequestType.familyLink,
            devoteeId: 'd1',
            devoteeCode: 'LB-000123',
            fullName: 'Bhavesh Patel',
            status: RequestStatus.pending,
            submittedAt: DateTime(2026, 12, 10),
          ),
        ],
        changeDetails: {
          'cr-2': ChangeRequestDetail(
            request: SentRequest.fromJson({
              'id': 'cr-2',
              'request_type': 'family_link',
              'status': 'pending',
              'proposed': {'relative_name': 'Kokila Patel'},
              'submitted_at': '2026-12-10T00:00:00Z',
              'relationship': {'code': 'mother', 'label_en': 'Mother'},
            }),
            devotee: _match('d1', 'Bhavesh Patel'),
            changes: const [],
            matches: [
              _match('k1', 'Kokila Patel', reasons: ['name']),
            ],
            canReview: true,
          ),
        },
      );
      await pumpSignedIn(tester, _reviewer, requests: requests);
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'menu-change-requests');
      await _tapKey(tester, 'change-request-cr-2');

      expect(find.text('Mother: Kokila Patel'), findsOneWidget);
      await _tapKey(tester, 'review-approve');
      expect(find.text('Choose who the relative is.'), findsOneWidget);
      await _tapKey(tester, 'match-k1');
      await _tapKey(tester, 'review-approve');
      expect(requests.calls, ['approve-change:cr-2:k1']);
    });

    testWidgets('an editor without the review permission has no review menu', (
      tester,
    ) async {
      await pumpSignedIn(tester, const {Permission.devoteeRead});
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('menu-registrations')), findsNothing);
      expect(find.byKey(const Key('menu-change-requests')), findsNothing);
    });
  });
}
