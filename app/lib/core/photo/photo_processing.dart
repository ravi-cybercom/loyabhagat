import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../errors/app_exception.dart';
import 'photo_models.dart';

/// Size of the saved photo and of the list thumbnail, in pixels (square).
const photoSize = 1024;
const thumbSize = 256;

/// Turns a picked image into a square, upright JPEG and a thumbnail, on the
/// phone, so uploads stay small (about 150 KB and 20 KB). Runs in a
/// background isolate through `compute`.
PreparedPhoto preparePhoto(Uint8List input) {
  final decoded = img.decodeImage(input);
  if (decoded == null) {
    throw const AppException(
      'This file is not a photo the app can read',
      code: 'photo_unreadable',
    );
  }
  final upright = img.bakeOrientation(decoded);
  final side = upright.width < upright.height ? upright.width : upright.height;
  final square = img.copyCrop(
    upright,
    x: (upright.width - side) ~/ 2,
    y: (upright.height - side) ~/ 2,
    width: side,
    height: side,
  );
  img.Image fit(int size) => side > size
      ? img.copyResize(
          square,
          width: size,
          height: size,
          interpolation: img.Interpolation.average,
        )
      : square;
  return PreparedPhoto(
    img.encodeJpg(fit(photoSize), quality: 82),
    img.encodeJpg(fit(thumbSize), quality: 75),
  );
}
