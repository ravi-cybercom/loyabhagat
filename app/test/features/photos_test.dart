import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/photo/photo_providers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_devotees.dart';
import '../support/fake_photos.dart';
import '../support/pump.dart';

const _editor = {Permission.devoteeRead, Permission.devoteeUpdate};

FakeDevoteeRepository _devotees() => FakeDevoteeRepository()
  ..add('1', 'Raj', 'Patel')
  ..add('2', 'Meena', 'Patel', gender: 'female');

Future<void> _openDevotees(WidgetTester tester) async {
  await tester.tap(find.text('Devotees'));
  await tester.pumpAndSettle();
}

CircleAvatar _avatar(WidgetTester tester, String key) => tester.widget(
  find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(CircleAvatar),
  ),
);

void main() {
  testWidgets('the list shows thumbnails only where the user may see them', (
    tester,
  ) async {
    final photos = FakePhotoRepository()
      ..seed('1')
      ..seed('2')
      ..hidden.add('2');
    await pumpSignedIn(tester, _editor, devotees: _devotees(), photos: photos);
    await _openDevotees(tester);

    expect(_avatar(tester, 'devotee-avatar-1').foregroundImage, isNotNull);
    expect(_avatar(tester, 'devotee-avatar-2').foregroundImage, isNull);
    expect(photos.calls.where((c) => c.startsWith('download:2/')), isEmpty);
  });

  testWidgets('a hidden photo shows a plain avatar with no way to change it', (
    tester,
  ) async {
    final photos = FakePhotoRepository()
      ..seed('2')
      ..hidden.add('2');
    await pumpSignedIn(tester, _editor, devotees: _devotees(), photos: photos);
    await _openDevotees(tester);
    await tester.tap(find.text('Meena Patel'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('profile-photo-none')), findsOneWidget);
    expect(find.byKey(const Key('profile-photo-menu')), findsNothing);
    expect(photos.calls.where((c) => c.startsWith('download:2/')), isEmpty);
  });

  testWidgets('takes a new photo and shows it', (tester) async {
    final photos = FakePhotoRepository();
    final picker = FakePhotoPicker();
    await pumpSignedIn(
      tester,
      _editor,
      devotees: _devotees(),
      photos: photos,
      picker: picker,
    );
    await _openDevotees(tester);
    await tester.tap(find.text('Raj Patel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile-photo-none')), findsOneWidget);

    await tester.tap(find.byKey(const Key('profile-photo-menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('photo-remove')), findsNothing);
    await tester.tap(find.byKey(const Key('photo-camera')));
    await tester.pumpAndSettle();

    expect(picker.asked, [PhotoSourceKind.camera]);
    expect(photos.calls, contains('upload:1'));
    expect(find.text('Photo saved.'), findsOneWidget);
    expect(find.byKey(const Key('profile-photo-p1')), findsOneWidget);
    expect(_avatar(tester, 'profile-photo-p1').foregroundImage, isNotNull);
  });

  testWidgets('a cancelled pick uploads nothing', (tester) async {
    final photos = FakePhotoRepository();
    final picker = FakePhotoPicker()..result = null;
    await pumpSignedIn(
      tester,
      _editor,
      devotees: _devotees(),
      photos: photos,
      picker: picker,
    );
    await _openDevotees(tester);
    await tester.tap(find.text('Raj Patel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('profile-photo-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('photo-gallery')));
    await tester.pumpAndSettle();

    expect(picker.asked, [PhotoSourceKind.gallery]);
    expect(photos.calls.where((c) => c.startsWith('upload')), isEmpty);
  });

  testWidgets('removes a photo with a reason', (tester) async {
    final photos = FakePhotoRepository()..seed('1');
    await pumpSignedIn(tester, _editor, devotees: _devotees(), photos: photos);
    await _openDevotees(tester);
    await tester.tap(find.text('Raj Patel'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profile-photo-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('photo-remove')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reason')), 'Old photo');
    await tester.tap(find.byKey(const Key('reason-submit')));
    await tester.pumpAndSettle();

    expect(photos.calls, contains('remove:1:Old photo'));
    expect(find.byKey(const Key('profile-photo-none')), findsOneWidget);
    expect(find.text('Photo removed.'), findsOneWidget);
  });

  testWidgets('without photo rights the photo is shown but not changed', (
    tester,
  ) async {
    final photos = FakePhotoRepository()
      ..seed('1')
      ..canManage = false;
    await pumpSignedIn(tester, _editor, devotees: _devotees(), photos: photos);
    await _openDevotees(tester);
    await tester.tap(find.text('Raj Patel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile-photo-p1')), findsOneWidget);
    expect(find.byKey(const Key('profile-photo-menu')), findsNothing);
  });
}
