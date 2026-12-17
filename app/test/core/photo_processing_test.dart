import 'dart:typed_data';

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/photo/photo_models.dart';
import 'package:loya_bhagat/core/photo/photo_processing.dart';

void main() {
  test('crops to a square and shrinks to the photo and thumbnail sizes', () {
    final wide = img.Image(width: 2000, height: 1200);
    img.fill(wide, color: img.ColorRgb8(200, 120, 40));
    final out = preparePhoto(img.encodePng(wide));

    final full = img.decodeJpg(out.full)!;
    final thumb = img.decodeJpg(out.thumb)!;
    expect((full.width, full.height), (photoSize, photoSize));
    expect((thumb.width, thumb.height), (thumbSize, thumbSize));
    expect(out.thumb.length, lessThan(out.full.length));
  });

  test('keeps a small photo at its own size', () {
    final small = img.Image(width: 300, height: 400);
    final out = preparePhoto(img.encodePng(small));
    final full = img.decodeJpg(out.full)!;
    expect((full.width, full.height), (300, 300));
  });

  test('refuses a file that is not an image', () {
    expect(
      () => preparePhoto(Uint8List.fromList([1, 2, 3, 4])),
      throwsA(isA<AppException>()),
    );
  });

  test('photo ids are version 4 UUIDs, and paths match the storage rule', () {
    final id = newPhotoId(Random(1));
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(id),
      isTrue,
    );
    expect(photoPath('d1', id), 'd1/$id.jpg');
    expect(thumbPath('d1', id), 'd1/${id}_thumb.jpg');
  });

  test('a hidden photo arrives as no photo at all', () {
    final info = PhotoInfo.fromJson({'can_view': false, 'can_manage': false});
    expect(info.photo, isNull);
    final shown = PhotoInfo.fromJson({
      'can_view': true,
      'can_manage': true,
      'photo': {'id': 'p', 'path': 'd/p.jpg', 'thumb_path': 'd/p_thumb.jpg'},
    });
    expect(shown.photo!.thumbPath, 'd/p_thumb.jpg');
  });
}
